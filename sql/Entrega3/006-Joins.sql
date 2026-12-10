-- 006 Joins: todos los tipos de JOIN aplicados al esquema del restaurante.
-- Solo consultas (SELECT); no modifica datos.
--
-- Cada consulta indica:
--   * Pregunta de negocio: lo que responde.
--   * Filas que conserva: que filas deja pasar el tipo de JOIN usado.
--
-- ============================================================
-- RESUMEN: que filas conserva cada tipo de JOIN (A = izquierda, B = derecha)
-- ============================================================
-- INNER JOIN       Solo las filas de A que tienen pareja en B (y viceversa).
--                  Si una fila no tiene pareja, desaparece del resultado.
-- LEFT JOIN        Todas las filas de A. Si no hay pareja en B, las columnas de B salen NULL.
-- RIGHT JOIN       Todas las filas de B. Si no hay pareja en A, las columnas de A salen NULL.
-- FULL OUTER JOIN  Todas las filas de A y todas las de B; las que no tienen pareja
--                  salen con NULL del lado contrario.
-- CROSS JOIN       Producto cartesiano: cada fila de A con cada fila de B (n x m filas).
--                  No tiene condicion de union.
-- SELF JOIN        Una tabla unida consigo misma usando dos alias; conserva las filas
--                  segun el tipo de JOIN que se use (aqui INNER).
--
-- ON vs WHERE en un JOIN externo:
--   * Una condicion en el ON decide QUE FILAS DE LA TABLA OPCIONAL SE EMPAREJAN;
--     las filas de la tabla preservada se conservan siempre.
--   * La misma condicion en el WHERE se aplica DESPUES del JOIN y elimina las filas
--     con NULL, convirtiendo en la practica el LEFT JOIN en un INNER JOIN.
--   Ver consultas 3 y 4 (comparacion directa).

-- 1. INNER JOIN de varias tablas
-- Pregunta de negocio: ¿Que se pidio en cada pedido, quien lo pidio, de que categoria
--   es cada producto y cuanto vale cada linea?
-- Filas que conserva: solo las lineas de pedido que tienen pedido, cliente, producto y
--   categoria (en este esquema todas, porque las claves foraneas son obligatorias).
--   Un pedido sin lineas, o un cliente sin pedidos, no aparecerian.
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

-- 2. LEFT JOIN: todos los clientes con su cantidad de pedidos
-- Pregunta de negocio: ¿Cuantos pedidos ha hecho cada cliente, incluyendo los que
--   todavia no han hecho ninguno?
-- Filas que conserva: TODOS los clientes (tabla izquierda). Los que no tienen pedidos
--   salen con cantidad_pedidos = 0 porque COUNT(p.id_pedido) no cuenta los NULL.
SELECT
    c.id_cliente,
    c.nombre,
    COUNT(p.id_pedido) AS cantidad_pedidos
FROM cliente AS c
LEFT JOIN pedido AS p ON p.id_cliente = c.id_cliente
GROUP BY c.id_cliente, c.nombre
ORDER BY cantidad_pedidos DESC, c.nombre;

-- 3. LEFT JOIN con una condicion sobre la tabla derecha DENTRO del ON
-- Pregunta de negocio: ¿Cuantos pedidos ENTREGADOS tiene cada cliente? Todos los
--   clientes deben aparecer, aunque no tengan ninguno entregado.
-- Filas que conserva: TODOS los clientes. La condicion p.estado = 'Entregado' esta en
--   el ON, asi que solo limita que pedidos se emparejan; un cliente sin pedidos
--   entregados sale con 0 en lugar de desaparecer.
SELECT
    c.id_cliente,
    c.nombre,
    COUNT(p.id_pedido) AS pedidos_entregados
FROM cliente AS c
LEFT JOIN pedido AS p
       ON p.id_cliente = c.id_cliente
      AND p.estado = 'Entregado'
GROUP BY c.id_cliente, c.nombre
ORDER BY pedidos_entregados DESC, c.nombre;

-- 4. Comparacion: la MISMA condicion en el WHERE (resultado distinto)
-- Pregunta de negocio: ¿Que clientes tienen al menos un pedido entregado? (no es la
--   misma pregunta que la consulta 3)
-- Filas que conserva: el WHERE se aplica despues del LEFT JOIN y elimina las filas con
--   p.estado NULL o distinto de 'Entregado'. Los clientes sin pedidos entregados
--   desaparecen: el LEFT JOIN se comporta como un INNER JOIN.
SELECT
    c.id_cliente,
    c.nombre,
    COUNT(p.id_pedido) AS pedidos_entregados
FROM cliente AS c
LEFT JOIN pedido AS p ON p.id_cliente = c.id_cliente
WHERE p.estado = 'Entregado'
GROUP BY c.id_cliente, c.nombre
ORDER BY pedidos_entregados DESC, c.nombre;

-- 5. LEFT JOIN con varias condiciones en el ON (tabla derecha: reserva)
-- Pregunta de negocio: ¿Que mesas tienen una reserva activa el 25 de octubre de 2026
--   y cuales estan libres ese dia?
-- Filas que conserva: TODAS las mesas. Solo se emparejan las reservas de esa fecha con
--   estado Pendiente o Confirmada (condiciones en el ON); las mesas sin reserva ese
--   dia salen con NULL en las columnas de reserva.
SELECT
    m.numero AS numero_mesa,
    m.capacidad,
    r.hora,
    r.hora_fin,
    r.estado AS estado_reserva
FROM mesa AS m
LEFT JOIN reserva AS r
       ON r.id_mesa = m.id_mesa
      AND r.fecha = DATE '2026-10-25'
      AND r.estado IN ('Pendiente', 'Confirmada')
ORDER BY m.numero, r.hora;

-- 6. RIGHT JOIN: todas las mesas con sus pedidos
-- Pregunta de negocio: ¿Que pedidos se han hecho en cada mesa y cuales mesas nunca
--   han tenido pedidos?
-- Filas que conserva: TODAS las mesas (tabla derecha). Las mesas sin pedidos salen
--   con id_pedido y estado en NULL. Los pedidos sin mesa (para llevar) NO aparecen.
SELECT
    m.numero AS numero_mesa,
    m.ubicacion,
    p.id_pedido,
    p.estado
FROM pedido AS p
RIGHT JOIN mesa AS m ON m.id_mesa = p.id_mesa
ORDER BY m.numero, p.id_pedido;

-- 7. FULL OUTER JOIN: pedidos y atenciones
-- Pregunta de negocio: ¿Que pedidos no tienen ningun mesero que los haya atendido y
--   que atenciones apuntan a pedidos inexistentes?
-- Filas que conserva: TODOS los pedidos y TODAS las atenciones. El WHERE deja solo las
--   que no tienen pareja del otro lado (con las claves foraneas actuales, una atencion
--   siempre tiene pedido, por lo que el resultado son los pedidos sin atencion).
SELECT
    p.id_pedido,
    p.estado,
    a.id_atencion,
    a.fch_hora_de_atencion
FROM pedido AS p
FULL OUTER JOIN atencion AS a ON a.id_pedido = p.id_pedido
WHERE p.id_pedido IS NULL OR a.id_atencion IS NULL
ORDER BY p.id_pedido;

-- 8. CROSS JOIN: todas las combinaciones mesero - mesa
-- Pregunta de negocio: ¿Que asignaciones posibles de mesero a mesa hay para armar
--   los turnos?
-- Filas que conserva: TODAS las combinaciones, sin condicion de union.
--   (numero de meseros) x (numero de mesas) filas.
SELECT
    e.nombre AS mesero,
    m.numero AS numero_mesa,
    m.ubicacion
FROM mesero AS me
JOIN empleado AS e ON e.id_empleado = me.id_empleado
CROSS JOIN mesa AS m
ORDER BY e.nombre, m.numero;

-- 9. SELF JOIN: parejas de empleados con el mismo cargo
-- Pregunta de negocio: ¿Que empleados comparten cargo (por ejemplo, para cubrirse
--   entre si)?
-- Filas que conserva: pares (e1, e2) con el mismo cargo. La condicion
--   e2.id_empleado > e1.id_empleado evita que un empleado se empareje consigo mismo y
--   que cada pareja salga dos veces (A-B y B-A). Cargos con un solo empleado no aparecen.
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

-- 10. SELF JOIN: clientes que han pedido en mesas distintas
-- Pregunta de negocio: ¿Que clientes han estado en mas de una mesa?
-- Filas que conserva: pares de pedidos (p1, p2) del mismo cliente con mesas distintas.
--   Los clientes con un solo pedido, o que siempre usaron la misma mesa, no aparecen.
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

-- 11. LEFT JOIN encadenados sobre una tabla N:M
-- Pregunta de negocio: ¿Que ingredientes lleva cada producto, incluso los productos
--   que todavia no tienen receta registrada?
-- Filas que conserva: TODOS los productos. Los que no tienen ingredientes salen con
--   NULL en ingrediente y cantidad.
SELECT
    pr.nombre AS producto,
    i.nombre AS ingrediente,
    pi.cantidad_necesaria,
    i.unidad_medida
FROM producto AS pr
LEFT JOIN producto_ingrediente AS pi ON pi.id_producto = pr.id_producto
LEFT JOIN ingrediente AS i ON i.id_ingrediente = pi.id_ingrediente
ORDER BY pr.nombre, i.nombre;

-- 12. Semi-join (EXISTS): clientes con reserva confirmada
-- Pregunta de negocio: ¿Que clientes tienen al menos una reserva confirmada?
-- Filas que conserva: cada cliente UNA sola vez si existe alguna reserva confirmada.
--   A diferencia de un INNER JOIN, no duplica al cliente por cada reserva.
SELECT c.id_cliente, c.nombre
FROM cliente AS c
WHERE EXISTS (
    SELECT 1
      FROM reserva AS r
     WHERE r.id_cliente = c.id_cliente
       AND r.estado = 'Confirmada'
)
ORDER BY c.nombre;

-- 13. Anti-join (NOT EXISTS): mesas sin reservas activas
-- Pregunta de negocio: ¿Que mesas no tienen ninguna reserva pendiente o confirmada?
-- Filas que conserva: solo las mesas para las que NO existe una reserva activa.
SELECT m.numero, m.capacidad, m.ubicacion
FROM mesa AS m
WHERE NOT EXISTS (
    SELECT 1
      FROM reserva AS r
     WHERE r.id_mesa = m.id_mesa
       AND r.estado IN ('Pendiente', 'Confirmada')
)
ORDER BY m.numero;

-- 14. JOIN de subtipo + LEFT JOIN a la relacion
-- Pregunta de negocio: ¿Cuantos platos ha preparado cada cocinero, incluso si todavia
--   no ha preparado ninguno?
-- Filas que conserva: TODOS los cocineros (INNER JOIN con empleado para obtener el
--   nombre; LEFT JOIN con prepara para no perder a los que no tienen registros).
SELECT
    e.nombre AS cocinero,
    co.especialidad,
    COALESCE(SUM(pp.cantidad_platos), 0) AS platos_preparados
FROM cocinero AS co
JOIN empleado AS e ON e.id_empleado = co.id_empleado
LEFT JOIN prepara AS pp ON pp.id_empleado = co.id_empleado
GROUP BY e.nombre, co.especialidad
ORDER BY platos_preparados DESC;
