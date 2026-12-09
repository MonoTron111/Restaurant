-- 007 Verificacion de dependencias funcionales (X -> Y)
-- Una dependencia X -> Y se cumple en los datos si cada valor de X
-- tiene un unico valor de Y. Cada consulta devuelve las violaciones:
-- 0 filas = la dependencia se cumple con los datos actuales.
-- Solo consultas (SELECT); no modifica datos.

-- A. Dependencias que SI deben cumplirse (devuelven 0 filas)

-- A1. nombre -> id_cargo (cargo)
SELECT nombre, COUNT(DISTINCT id_cargo) AS valores
FROM cargo
GROUP BY nombre
HAVING COUNT(DISTINCT id_cargo) > 1;

-- A2. numero -> capacidad, ubicacion (mesa)
SELECT numero, COUNT(DISTINCT (capacidad, ubicacion)) AS valores
FROM mesa
GROUP BY numero
HAVING COUNT(DISTINCT (capacidad, ubicacion)) > 1;

-- A3. email -> id_cliente (cliente)
SELECT email, COUNT(DISTINCT id_cliente) AS valores
FROM cliente
WHERE email IS NOT NULL
GROUP BY email
HAVING COUNT(DISTINCT id_cliente) > 1;

-- A4. (id_pedido, numero_linea) -> id_producto, cantidad, precio_unitario (item_pedido)
SELECT id_pedido, numero_linea, COUNT(*) AS filas
FROM item_pedido
GROUP BY id_pedido, numero_linea
HAVING COUNT(*) > 1;

-- A5. (id_producto, id_ingrediente) -> cantidad_necesaria (producto_ingrediente)
SELECT id_producto, id_ingrediente, COUNT(DISTINCT cantidad_necesaria) AS valores
FROM producto_ingrediente
GROUP BY id_producto, id_ingrediente
HAVING COUNT(DISTINCT cantidad_necesaria) > 1;

-- B. Dependencias que NO existen: por eso estas tablas no se descomponen.
-- B1 y B3 devuelven filas (X tiene varios valores de Y, luego X -/-> Y).

-- B1. id_cargo -/-> salario (empleado): el salario no lo determina el cargo
SELECT id_cargo, COUNT(DISTINCT salario) AS salarios_distintos
FROM empleado
GROUP BY id_cargo
HAVING COUNT(DISTINCT salario) > 1;

-- B2. id_producto -/-> precio_unitario (item_pedido): el precio de la linea
-- es un historico del momento de la venta; puede diferir del precio actual.
-- Esta consulta lista las lineas cuyo precio ya difiere del precio actual:
-- con los datos semilla devuelve 0 filas, pero aparece una fila en cuanto se
-- actualiza producto.precio (por ejemplo, con el disparador de la migracion 010).
SELECT ip.id_pedido, ip.numero_linea, pr.nombre,
       ip.precio_unitario AS precio_vendido,
       pr.precio AS precio_actual
FROM item_pedido AS ip
JOIN producto AS pr ON pr.id_producto = ip.id_producto
WHERE ip.precio_unitario <> pr.precio;

-- B3. id_cliente -/-> id_mesa (pedido): un cliente puede usar varias mesas
SELECT id_cliente, COUNT(DISTINCT id_mesa) AS mesas_distintas
FROM pedido
WHERE id_mesa IS NOT NULL
GROUP BY id_cliente
HAVING COUNT(DISTINCT id_mesa) > 1;

-- C. Cierre de atributos: comprobacion de superclaves
-- Una columna es superclave si identifica una sola fila (conteo = total de filas).
SELECT 'empleado.id_empleado' AS candidata,
       COUNT(DISTINCT id_empleado) = COUNT(*) AS es_superclave
FROM empleado
UNION ALL
SELECT 'cliente.email', COUNT(DISTINCT email) = COUNT(email) FROM cliente
UNION ALL
SELECT 'mesa.numero', COUNT(DISTINCT numero) = COUNT(*) FROM mesa
UNION ALL
SELECT 'producto.nombre', COUNT(DISTINCT nombre) = COUNT(*) FROM producto;
