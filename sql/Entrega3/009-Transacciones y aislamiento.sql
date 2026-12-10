-- 009 Transacciones y niveles de aislamiento (PostgreSQL)
-- Los bloques marcados "Sesion A" y "Sesion B" se ejecutan en DOS conexiones
-- distintas (dos ventanas de psql o pgAdmin), en el orden indicado por los pasos.
-- Cada escenario termina con ROLLBACK para no alterar los datos semilla.

-- ============================================================
-- PARTE 1. Propiedades ACID y control de transaccion (una sola sesion)
-- ============================================================
-- Los escenarios 1.1 y 1.3 terminan en COMMIT (los cambios quedan guardados);
-- el 1.2 muestra un ROLLBACK a proposito. La limpieza al final de la parte deja
-- los datos semilla como estaban.

-- 1.1 Atomicidad con COMMIT: un pedido y sus lineas se guardan juntos.
BEGIN;
    INSERT INTO pedido (id_pedido, id_cliente, id_mesa, id_empleado_registra, cant_personas)
    VALUES (100, 1, 2, 1, 2);

    INSERT INTO item_pedido (id_pedido, numero_linea, id_producto, cantidad, precio_unitario)
    VALUES (100, 1, 2, 1, 28000),
           (100, 2, 1, 2, 7000);
COMMIT;  -- se confirman el pedido y sus dos lineas

SELECT id_pedido, subtotal FROM v_pedido_resumen WHERE id_pedido = 100;

-- 1.2 ROLLBACK: lo hecho dentro de la transaccion se descarta.
BEGIN;
    UPDATE producto SET precio = precio * 10 WHERE id_categoria = 3;  -- error de digitacion
    SELECT id_producto, nombre, precio FROM producto WHERE id_categoria = 3;
ROLLBACK;  -- los precios de los postres vuelven a su valor anterior

SELECT id_producto, nombre, precio FROM producto WHERE id_categoria = 3;

-- 1.3 SAVEPOINT con COMMIT: deshacer solo una parte y confirmar el resto.
BEGIN;
    INSERT INTO pedido (id_pedido, id_cliente, id_mesa, id_empleado_registra, cant_personas)
    VALUES (101, 2, 3, 1, 1);
    INSERT INTO item_pedido (id_pedido, numero_linea, id_producto, cantidad, precio_unitario)
    VALUES (101, 1, 2, 1, 28000);

    SAVEPOINT antes_linea_2;
    INSERT INTO item_pedido (id_pedido, numero_linea, id_producto, cantidad, precio_unitario)
    VALUES (101, 2, 3, 5, 9000);           -- cantidad equivocada
    ROLLBACK TO SAVEPOINT antes_linea_2;   -- se deshace solo la linea 2

    INSERT INTO item_pedido (id_pedido, numero_linea, id_producto, cantidad, precio_unitario)
    VALUES (101, 2, 3, 1, 9000);           -- linea 2 corregida
COMMIT;  -- se guarda el pedido 101 con sus lineas 1 y 2 (la equivocada no existe)

SELECT numero_linea, id_producto, cantidad FROM item_pedido WHERE id_pedido = 101 ORDER BY 1;

-- 1.4 Consistencia: una restriccion violada aborta la transaccion completa.
-- (Se deja comentado porque produce un error; ejecutar las lineas una a una.)
-- BEGIN;
--     UPDATE producto SET precio = 9000 WHERE id_producto = 1;
--     UPDATE producto SET precio = -1 WHERE id_producto = 2;   -- viola ck_producto_precio
-- ROLLBACK;  -- la transaccion queda abortada; el precio de id_producto = 1 no cambia

-- Limpieza de la parte 1 (borra los pedidos 100 y 101 y su auditoria).
DELETE FROM pedido_auditoria WHERE id_pedido IN (100, 101);
DELETE FROM pedido WHERE id_pedido IN (100, 101);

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
-- Registrar un pedido con REPEATABLE READ y confirmarlo. Si la base responde con el
-- error 40001 (could not serialize access), la aplicacion repite la transaccion.
BEGIN ISOLATION LEVEL REPEATABLE READ;
    CALL sp_registrar_pedido(
        1, 2, 1, 2,
        '[{"id_producto": 2, "cantidad": 1}, {"id_producto": 1, "cantidad": 2}]'::JSONB,
        NULL
    );
COMMIT;

SELECT id_pedido, estado, subtotal FROM v_pedido_resumen ORDER BY id_pedido DESC LIMIT 1;

-- Limpieza: borra los pedidos creados por este script (los datos semilla llegan
-- hasta el pedido 7).
DELETE FROM pedido_auditoria WHERE id_pedido > 7;
DELETE FROM pedido WHERE id_pedido > 7;
