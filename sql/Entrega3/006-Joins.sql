-- 006 Joins: todos los tipos de JOIN aplicados al esquema del restaurante.
-- Solo consultas (SELECT); no modifica datos.

-- 1. INNER JOIN de varias tablas: detalle completo de cada linea de pedido
SELECT
    p.id_pedido,
    c.nombre AS cliente,
    ca.nombre AS categoria,
    pr.nombre AS producto,
    ip.cantidad,
    ip.precio_unitario,
    ip.cantidad * ip.precio_unitario AS total_linea
FROM pedido AS p
JOIN cliente AS c ON c.id_cliente = p.id_cliente
JOIN item_pedido AS ip ON ip.id_pedido = p.id_pedido
JOIN producto AS pr ON pr.id_producto = ip.id_producto
JOIN categoria AS ca ON ca.id_categoria = pr.id_categoria
ORDER BY p.id_pedido, ip.numero_linea;

-- 2. LEFT JOIN: todos los clientes con la cantidad de pedidos (incluye 0)
SELECT
    c.id_cliente,
    c.nombre,
    COUNT(p.id_pedido) AS cantidad_pedidos
FROM cliente AS c
LEFT JOIN pedido AS p ON p.id_cliente = c.id_cliente
GROUP BY c.id_cliente, c.nombre
ORDER BY cantidad_pedidos DESC, c.nombre;

-- 3. RIGHT JOIN: todas las mesas con sus pedidos (mesas sin pedidos salen con NULL)
SELECT
    m.numero AS numero_mesa,
    m.ubicacion,
    p.id_pedido,
    p.estado
FROM pedido AS p
RIGHT JOIN mesa AS m ON m.id_mesa = p.id_mesa
ORDER BY m.numero, p.id_pedido;

-- 4. FULL OUTER JOIN: pedidos y atenciones, mostrando los que no tienen pareja
-- en cualquiera de los dos lados
SELECT
    p.id_pedido,
    p.estado,
    a.id_atencion,
    a.fch_hora_de_atencion
FROM pedido AS p
FULL OUTER JOIN atencion AS a ON a.id_pedido = p.id_pedido
WHERE p.id_pedido IS NULL OR a.id_atencion IS NULL
ORDER BY p.id_pedido;

-- 5. CROSS JOIN: todas las combinaciones mesero - mesa (base para planear turnos)
SELECT
    e.nombre AS mesero,
    m.numero AS numero_mesa,
    m.ubicacion
FROM mesero AS me
JOIN empleado AS e ON e.id_empleado = me.id_empleado
CROSS JOIN mesa AS m
ORDER BY e.nombre, m.numero;

-- 6. SELF JOIN: parejas de empleados con el mismo cargo
SELECT
    c.nombre AS cargo,
    e1.nombre AS empleado_1,
    e2.nombre AS empleado_2
FROM empleado AS e1
JOIN empleado AS e2
  ON e2.id_cargo = e1.id_cargo
 AND e2.id_empleado > e1.id_empleado
JOIN cargo AS c ON c.id_cargo = e1.id_cargo
ORDER BY c.nombre, e1.nombre;

-- 7. SELF JOIN: clientes que han pedido en mesas distintas
SELECT DISTINCT
    c.nombre AS cliente,
    p1.id_pedido AS pedido_1,
    p1.id_mesa AS mesa_1,
    p2.id_pedido AS pedido_2,
    p2.id_mesa AS mesa_2
FROM pedido AS p1
JOIN pedido AS p2
  ON p2.id_cliente = p1.id_cliente
 AND p2.id_pedido > p1.id_pedido
 AND p2.id_mesa <> p1.id_mesa
JOIN cliente AS c ON c.id_cliente = p1.id_cliente
ORDER BY cliente, pedido_1;

-- 8. JOIN con tabla de relacion N:M: ingredientes por producto, incluso productos sin receta
SELECT
    pr.nombre AS producto,
    i.nombre AS ingrediente,
    pi.cantidad_necesaria,
    i.unidad_medida
FROM producto AS pr
LEFT JOIN producto_ingrediente AS pi ON pi.id_producto = pr.id_producto
LEFT JOIN ingrediente AS i ON i.id_ingrediente = pi.id_ingrediente
ORDER BY pr.nombre, i.nombre;

-- 9. Semi-join (EXISTS): clientes que tienen al menos una reserva confirmada
SELECT c.id_cliente, c.nombre
FROM cliente AS c
WHERE EXISTS (
    SELECT 1
      FROM reserva AS r
     WHERE r.id_cliente = c.id_cliente
       AND r.estado = 'Confirmada'
)
ORDER BY c.nombre;

-- 10. Anti-join (NOT EXISTS): mesas sin reservas activas
SELECT m.numero, m.capacidad, m.ubicacion
FROM mesa AS m
WHERE NOT EXISTS (
    SELECT 1
      FROM reserva AS r
     WHERE r.id_mesa = m.id_mesa
       AND r.estado IN ('Pendiente', 'Confirmada')
)
ORDER BY m.numero;

-- 11. Cocineros y cantidad de platos preparados (JOIN de subtipo + relacion)
SELECT
    e.nombre AS cocinero,
    co.especialidad,
    COALESCE(SUM(pp.cantidad_platos), 0) AS platos_preparados
FROM cocinero AS co
JOIN empleado AS e ON e.id_empleado = co.id_empleado
LEFT JOIN prepara AS pp ON pp.id_empleado = co.id_empleado
GROUP BY e.nombre, co.especialidad
ORDER BY platos_preparados DESC;
