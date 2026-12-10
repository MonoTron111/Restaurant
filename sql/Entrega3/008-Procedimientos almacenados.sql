-- Migracion 008: procedimientos y funciones almacenadas.

BEGIN;

-- 1. Funcion: total de un pedido (suma de sus lineas).
CREATE OR REPLACE FUNCTION fn_total_pedido(p_id_pedido INTEGER)
RETURNS NUMERIC(12,2)
LANGUAGE sql
STABLE
AS $$
    SELECT COALESCE(SUM(cantidad * precio_unitario), 0)::NUMERIC(12,2)
      FROM item_pedido
     WHERE id_pedido = p_id_pedido;
$$;


-- 2. Procedimiento: registrar un pedido completo con sus lineas.
-- p_items es un arreglo JSON: [{"id_producto": 2, "cantidad": 1}, ...]
-- El precio de cada linea se toma del producto en el momento del pedido.
-- Todo ocurre en la transaccion del llamador: si algo falla, no se guarda nada.
CREATE OR REPLACE PROCEDURE sp_registrar_pedido(
    p_id_cliente INTEGER,
    p_id_mesa INTEGER,
    p_id_empleado INTEGER,
    p_cant_personas INTEGER,
    p_items JSONB,
    INOUT p_id_pedido INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_item JSONB;
    v_linea INTEGER := 0;
    v_producto producto%ROWTYPE;
    v_cantidad INTEGER;
BEGIN
    IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array'
       OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'El pedido debe incluir al menos un producto';
    END IF;

    IF p_cant_personas IS NULL OR p_cant_personas <= 0 THEN
        RAISE EXCEPTION 'La cantidad de personas debe ser mayor que cero';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM cliente WHERE id_cliente = p_id_cliente) THEN
        RAISE EXCEPTION 'El cliente % no existe', p_id_cliente;
    END IF;

    IF p_id_mesa IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM mesa WHERE id_mesa = p_id_mesa) THEN
        RAISE EXCEPTION 'La mesa % no existe', p_id_mesa;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM empleado WHERE id_empleado = p_id_empleado) THEN
        RAISE EXCEPTION 'El empleado % no existe', p_id_empleado;
    END IF;

    INSERT INTO pedido (id_cliente, id_mesa, id_empleado_registra, cant_personas)
    VALUES (p_id_cliente, p_id_mesa, p_id_empleado, p_cant_personas)
    RETURNING id_pedido INTO p_id_pedido;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
    LOOP
        v_linea := v_linea + 1;
        v_cantidad := (v_item ->> 'cantidad')::INTEGER;

        IF v_item ->> 'id_producto' IS NULL OR v_cantidad IS NULL OR v_cantidad <= 0 THEN
            RAISE EXCEPTION 'La linea % debe tener id_producto y una cantidad mayor que cero', v_linea;
        END IF;

        SELECT * INTO v_producto
          FROM producto
         WHERE id_producto = (v_item ->> 'id_producto')::INTEGER;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'El producto % no existe', v_item ->> 'id_producto';
        END IF;

        IF NOT v_producto.disponible THEN
            RAISE EXCEPTION 'El producto "%" no esta disponible', v_producto.nombre;
        END IF;

        INSERT INTO item_pedido (id_pedido, numero_linea, id_producto, cantidad, precio_unitario)
        VALUES (p_id_pedido, v_linea, v_producto.id_producto, v_cantidad, v_producto.precio);
    END LOOP;
END;
$$;


-- 3. Procedimiento: cambiar el estado de un pedido respetando el flujo permitido.
-- Pendiente -> Preparacion -> Listo -> Entregado
-- Pendiente / Preparacion / Listo -> Cancelado
CREATE OR REPLACE PROCEDURE sp_cambiar_estado_pedido(
    p_id_pedido INTEGER,
    p_nuevo_estado VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_actual VARCHAR(20);
BEGIN
    SELECT estado INTO v_actual
      FROM pedido
     WHERE id_pedido = p_id_pedido
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El pedido % no existe', p_id_pedido;
    END IF;

    IF NOT (
        (v_actual = 'Pendiente'   AND p_nuevo_estado IN ('Preparacion', 'Cancelado')) OR
        (v_actual = 'Preparacion' AND p_nuevo_estado IN ('Listo', 'Cancelado')) OR
        (v_actual = 'Listo'       AND p_nuevo_estado IN ('Entregado', 'Cancelado'))
    ) THEN
        RAISE EXCEPTION 'Transicion no permitida para el pedido %: % -> %',
            p_id_pedido, v_actual, p_nuevo_estado;
    END IF;

    UPDATE pedido
       SET estado = p_nuevo_estado
     WHERE id_pedido = p_id_pedido;
END;
$$;


-- 4. Procedimiento: crear una reserva validando datos basicos.
-- Las reglas de capacidad y cruce de horarios las aplican los disparadores de 002.
CREATE OR REPLACE PROCEDURE sp_crear_reserva(
    p_id_cliente INTEGER,
    p_id_mesa INTEGER,
    p_fecha DATE,
    p_hora TIME,
    p_hora_fin TIME,
    p_cant_personas INTEGER,
    INOUT p_id_reserva INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM cliente WHERE id_cliente = p_id_cliente) THEN
        RAISE EXCEPTION 'El cliente % no existe', p_id_cliente;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM mesa WHERE id_mesa = p_id_mesa) THEN
        RAISE EXCEPTION 'La mesa % no existe', p_id_mesa;
    END IF;

    IF p_cant_personas IS NULL OR p_cant_personas <= 0 THEN
        RAISE EXCEPTION 'La cantidad de personas debe ser mayor que cero';
    END IF;

    IF p_hora IS NULL OR p_hora_fin IS NULL OR p_hora_fin <= p_hora THEN
        RAISE EXCEPTION 'La hora de fin debe ser posterior a la hora de inicio';
    END IF;

    IF p_fecha IS NULL OR p_fecha < CURRENT_DATE THEN
        RAISE EXCEPTION 'No se puede reservar en una fecha pasada (%)', p_fecha;
    END IF;

    INSERT INTO reserva (id_cliente, id_mesa, fecha, hora, hora_fin, cant_personas, estado)
    VALUES (p_id_cliente, p_id_mesa, p_fecha, p_hora, p_hora_fin, p_cant_personas, 'Pendiente')
    RETURNING id_reserva INTO p_id_reserva;
END;
$$;


-- 5. Procedimiento: cancelar una reserva.
CREATE OR REPLACE PROCEDURE sp_cancelar_reserva(p_id_reserva INTEGER)
LANGUAGE plpgsql
AS $$
DECLARE
    v_estado VARCHAR(20);
BEGIN
    SELECT estado INTO v_estado
      FROM reserva
     WHERE id_reserva = p_id_reserva
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La reserva % no existe', p_id_reserva;
    END IF;

    IF v_estado NOT IN ('Pendiente', 'Confirmada') THEN
        RAISE EXCEPTION 'La reserva % esta en estado % y no se puede cancelar',
            p_id_reserva, v_estado;
    END IF;

    UPDATE reserva SET estado = 'Cancelada' WHERE id_reserva = p_id_reserva;
END;
$$;


-- 6. Funcion: ventas por rango de fechas (excluye pedidos cancelados).
CREATE OR REPLACE FUNCTION fn_ventas_por_rango(p_desde DATE, p_hasta DATE)
RETURNS TABLE (
    categoria VARCHAR,
    unidades BIGINT,
    valor_vendido NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    SELECT ca.nombre,
           SUM(ip.cantidad)::BIGINT,
           SUM(ip.cantidad * ip.precio_unitario)
      FROM pedido AS p
      JOIN item_pedido AS ip ON ip.id_pedido = p.id_pedido
      JOIN producto AS pr ON pr.id_producto = ip.id_producto
      JOIN categoria AS ca ON ca.id_categoria = pr.id_categoria
     WHERE p.estado <> 'Cancelado'
       AND p.fecha_hora >= p_desde
       AND p.fecha_hora < p_hasta + 1
     GROUP BY ca.nombre
     ORDER BY 3 DESC;
$$;

COMMIT;


-- ============================================================
-- EJEMPLOS DE EJECUCION (con ROLLBACK: no alteran los datos semilla)
-- ============================================================

-- A. Registrar un pedido con dos lineas. El INOUT devuelve el id del pedido creado.
BEGIN;
CALL sp_registrar_pedido(
    1, 2, 1, 2,
    '[{"id_producto": 2, "cantidad": 1}, {"id_producto": 1, "cantidad": 2}]'::JSONB,
    NULL
);
-- Resultado esperado: una fila con p_id_pedido = <nuevo id>
ROLLBACK;

-- B. Flujo completo en un bloque: registrar, consultar el total y avanzar el estado.
BEGIN;
DO $$
DECLARE
    v_id INTEGER;
BEGIN
    CALL sp_registrar_pedido(1, 2, 1, 2, '[{"id_producto": 2, "cantidad": 1}]'::JSONB, v_id);
    RAISE NOTICE 'Pedido % con total %', v_id, fn_total_pedido(v_id);
    CALL sp_cambiar_estado_pedido(v_id, 'Preparacion');
    CALL sp_cambiar_estado_pedido(v_id, 'Listo');
    CALL sp_cambiar_estado_pedido(v_id, 'Entregado');
END;
$$;
ROLLBACK;

-- C. Crear y cancelar una reserva (el id de la reserva se recibe en una variable).
BEGIN;
DO $$
DECLARE
    v_reserva INTEGER;
BEGIN
    CALL sp_crear_reserva(1, 4, CURRENT_DATE + 7, '19:00', '21:00', 3, v_reserva);
    RAISE NOTICE 'Reserva creada: %', v_reserva;
    CALL sp_cancelar_reserva(v_reserva);
    RAISE NOTICE 'Reserva % cancelada', v_reserva;
END;
$$;
ROLLBACK;

-- D. Total de un pedido y ventas por categoria en un rango de fechas.
SELECT fn_total_pedido(1) AS total_pedido_1;
SELECT * FROM fn_ventas_por_rango('2026-10-01', '2026-10-31');

-- E. Ejemplos que DEBEN fallar (ejecutar uno a la vez; cada uno lanza un error):
-- CALL sp_registrar_pedido(999, 2, 1, 2, '[{"id_producto": 2, "cantidad": 1}]'::JSONB, NULL);
--     ERROR: El cliente 999 no existe
-- CALL sp_registrar_pedido(1, 999, 1, 2, '[{"id_producto": 2, "cantidad": 1}]'::JSONB, NULL);
--     ERROR: La mesa 999 no existe
-- CALL sp_registrar_pedido(1, 2, 1, 2, '[{"id_producto": 5, "cantidad": 1}]'::JSONB, NULL);
--     ERROR: El producto "Limonada" no esta disponible
-- CALL sp_crear_reserva(999, 4, CURRENT_DATE + 7, '19:00', '21:00', 3, NULL);
--     ERROR: El cliente 999 no existe
-- CALL sp_crear_reserva(1, 999, CURRENT_DATE + 7, '19:00', '21:00', 3, NULL);
--     ERROR: La mesa 999 no existe
-- CALL sp_cambiar_estado_pedido(1, 'Preparacion');
--     ERROR: Transicion no permitida para el pedido 1: Entregado -> Preparacion
-- CALL sp_cancelar_reserva(999);
--     ERROR: La reserva 999 no existe
