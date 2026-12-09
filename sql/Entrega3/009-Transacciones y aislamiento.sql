-- 009 Transacciones y niveles de aislamiento (PostgreSQL)
-- Los bloques marcados "Sesion A" y "Sesion B" se ejecutan en DOS conexiones
-- distintas (dos ventanas de psql o pgAdmin), en el orden indicado por los pasos.
-- Cada escenario termina con ROLLBACK para no alterar los datos semilla.

-- ============================================================
-- PARTE 1. Propiedades ACID y control de transaccion (una sola sesion)
-- ============================================================

-- 1.1 Atomicidad: un pedido y sus lineas se guardan juntos o no se guarda nada.
BEGIN;
    INSERT INTO pedido (id_cliente, id_mesa, id_empleado_registra, cant_personas)
    VALUES (1, 2, 1, 2);

    INSERT INTO item_pedido (id_pedido, numero_linea, id_producto, cantidad, precio_unitario)
    VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 2, 1, 28000);

    SELECT id_pedido, subtotal FROM v_pedido_resumen ORDER BY id_pedido DESC LIMIT 1;
ROLLBACK;  -- con COMMIT se confirmarian ambos INSERT; con ROLLBACK ninguno

-- 1.2 SAVEPOINT: deshacer solo una parte de la transaccion.
BEGIN;
    UPDATE producto SET precio = precio * 1.05 WHERE id_categoria = 1;   -- bebidas +5%

    SAVEPOINT antes_postres;
    UPDATE producto SET precio = precio * 10 WHERE id_categoria = 3;     -- error de digitacion
    ROLLBACK TO SAVEPOINT antes_postres;                                 -- se deshace solo esto

    SELECT id_categoria, nombre, precio FROM producto ORDER BY id_producto;
ROLLBACK;

-- 1.3 Consistencia: una restriccion violada aborta la transaccion completa.
BEGIN;
    UPDATE producto SET precio = 9000 WHERE id_producto = 1;
    UPDATE producto SET precio = -1 WHERE id_producto = 2;   -- viola ck_producto_precio
ROLLBACK;  -- la transaccion queda abortada; el precio de id_producto = 1 no cambia

-- ============================================================
-- PARTE 2. Niveles de aislamiento
-- ============================================================
-- PostgreSQL implementa 3 niveles reales:
--   READ COMMITTED (por defecto)  READ UNCOMMITTED se comporta igual (no hay lecturas sucias)
--   REPEATABLE READ               tambien evita lecturas fantasma
--   SERIALIZABLE                  equivale a ejecutar las transacciones una tras otra
--
-- Anomalia                 READ COMMITTED   REPEATABLE READ   SERIALIZABLE
-- Lectura sucia            No               No                No
-- Lectura no repetible     Posible          No                No
-- Lectura fantasma         Posible          No (en PG)        No
-- Anomalia de serializacion Posible         Posible           No

-- 2.1 Lectura no repetible en READ COMMITTED
-- Paso 1 | Sesion A: BEGIN ISOLATION LEVEL READ COMMITTED;
-- Paso 2 | Sesion A: SELECT precio FROM producto WHERE id_producto = 1;   -- 7000
-- Paso 3 | Sesion B: UPDATE producto SET precio = 7500 WHERE id_producto = 1;  (autocommit)
-- Paso 4 | Sesion A: SELECT precio FROM producto WHERE id_producto = 1;   -- 7500 (cambio!)
-- Paso 5 | Sesion A: ROLLBACK;
-- Paso 6 | Sesion B: UPDATE producto SET precio = 7000 WHERE id_producto = 1;  -- restaurar

-- 2.2 Mismo escenario en REPEATABLE READ: la sesion A ve siempre su instantanea
-- Paso 1 | Sesion A: BEGIN ISOLATION LEVEL REPEATABLE READ;
-- Paso 2 | Sesion A: SELECT precio FROM producto WHERE id_producto = 1;   -- 7000
-- Paso 3 | Sesion B: UPDATE producto SET precio = 7500 WHERE id_producto = 1;
-- Paso 4 | Sesion A: SELECT precio FROM producto WHERE id_producto = 1;   -- 7000 (igual)
-- Paso 5 | Sesion A: ROLLBACK;
-- Paso 6 | Sesion B: UPDATE producto SET precio = 7000 WHERE id_producto = 1;  -- restaurar

-- 2.3 Actualizacion concurrente en REPEATABLE READ: la segunda sesion falla
-- Paso 1 | Sesion A: BEGIN ISOLATION LEVEL REPEATABLE READ;
-- Paso 2 | Sesion A: SELECT estado FROM mesa WHERE id_mesa = 1;
-- Paso 3 | Sesion B: BEGIN; UPDATE mesa SET estado = 'ocupada' WHERE id_mesa = 1; COMMIT;
-- Paso 4 | Sesion A: UPDATE mesa SET estado = 'ocupada' WHERE id_mesa = 1;
--                    ERROR: could not serialize access due to concurrent update
-- Paso 5 | Sesion A: ROLLBACK;   (la aplicacion debe reintentar la transaccion)
-- Paso 6 | Sesion B: UPDATE mesa SET estado = 'disponible' WHERE id_mesa = 1;  -- restaurar

-- 2.4 Evitar la actualizacion perdida con bloqueo explicito (SELECT ... FOR UPDATE)
-- Paso 1 | Sesion A: BEGIN;
-- Paso 2 | Sesion A: SELECT estado FROM mesa WHERE id_mesa = 2 FOR UPDATE;
-- Paso 3 | Sesion B: BEGIN; SELECT estado FROM mesa WHERE id_mesa = 2 FOR UPDATE;
--                    -- Sesion B queda ESPERANDO hasta que A termine
-- Paso 4 | Sesion A: UPDATE mesa SET estado = 'ocupada' WHERE id_mesa = 2; COMMIT;
-- Paso 5 | Sesion B: obtiene el bloqueo y ve estado = 'ocupada'; ROLLBACK;
-- Paso 6 | Sesion A: UPDATE mesa SET estado = 'disponible' WHERE id_mesa = 2;  -- restaurar

-- 2.5 SERIALIZABLE: dos reservas simultaneas que se cruzan en la misma mesa
-- (cada sesion lee que no hay cruce y luego inserta; solo una puede confirmar)
-- Paso 1 | Sesion A: BEGIN ISOLATION LEVEL SERIALIZABLE;
-- Paso 2 | Sesion B: BEGIN ISOLATION LEVEL SERIALIZABLE;
-- Paso 3 | Sesion A: SELECT COUNT(*) FROM reserva
--                     WHERE id_mesa = 4 AND fecha = '2026-11-20' AND hora < '21:00' AND hora_fin > '19:00';
-- Paso 4 | Sesion B: la misma consulta SELECT COUNT(*) ...
-- Paso 5 | Sesion A: INSERT INTO reserva (id_cliente, id_mesa, fecha, hora, hora_fin, cant_personas, estado)
--                     VALUES (1, 4, '2026-11-20', '19:00', '21:00', 3, 'Pendiente');  COMMIT;
-- Paso 6 | Sesion B: INSERT INTO reserva (id_cliente, id_mesa, fecha, hora, hora_fin, cant_personas, estado)
--                     VALUES (2, 4, '2026-11-20', '19:30', '21:30', 3, 'Pendiente');
--                    ERROR: could not serialize access due to read/write dependencies
--                    (puede aparecer en el INSERT o en el COMMIT; la aplicacion reintenta)
-- Paso 7 | Limpiar: DELETE FROM reserva WHERE id_mesa = 4 AND fecha = '2026-11-20';

-- ============================================================
-- PARTE 3. Configuracion del nivel de aislamiento
-- ============================================================

-- Para una transaccion:
--   BEGIN ISOLATION LEVEL REPEATABLE READ;
--   BEGIN; SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
-- Para toda la sesion:
--   SET SESSION CHARACTERISTICS AS TRANSACTION ISOLATION LEVEL REPEATABLE READ;
-- Consultar el nivel actual:
SHOW transaction_isolation;

-- ============================================================
-- PARTE 4. Aislamiento aplicado a un procedimiento del proyecto
-- ============================================================
-- Registrar un pedido con el nivel adecuado y reintentar ante error 40001:
BEGIN ISOLATION LEVEL REPEATABLE READ;
    CALL sp_registrar_pedido(
        1, 2, 1, 2,
        '[{"id_producto": 2, "cantidad": 1}, {"id_producto": 1, "cantidad": 2}]'::JSONB,
        NULL
    );
ROLLBACK;  -- cambiar por COMMIT para confirmar el pedido
