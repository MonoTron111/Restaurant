-- 007 Dependencias funcionales (DF), claves y formas normales de cada tabla
-- Solo consultas (SELECT); no modifica datos.
--
-- Notacion: X -> Y significa que cada valor de X determina un unico valor de Y.
-- PK = clave primaria, CK = clave candidata, "no primo" = atributo que no forma
-- parte de ninguna clave candidata.
--
-- Criterios usados para justificar cada tabla:
--   1FN   Todos los atributos son atomicos (un solo valor por celda, sin listas).
--   2FN   1FN y ningun atributo no primo depende de una parte de una clave compuesta.
--   3FN   2FN y ningun atributo no primo depende de otro atributo no primo
--         (no hay dependencias transitivas).
--   BCNF  Para toda DF no trivial X -> Y, X es superclave. Es mas estricta que 3FN:
--         tambien exige que los atributos primos dependan solo de superclaves.
--
-- ============================================================
-- PARTE 1. DF, claves y formas normales por tabla
-- ============================================================
--
-- cargo
--   PK: id_cargo.  CK: nombre (UNIQUE).
--   DF: id_cargo -> nombre;  nombre -> id_cargo.
--   3FN: no hay atributos no primos (id_cargo y nombre son ambos claves), por lo que
--        no puede haber dependencias parciales ni transitivas.
--   BCNF: SI. Los dos determinantes (id_cargo y nombre) son claves candidatas.
--
-- empleado
--   PK: id_empleado.
--   DF: id_empleado -> nombre, fch_ingreso, salario, id_cargo.
--   3FN: la clave es simple (sin dependencias parciales). El salario no depende del
--        cargo (id_cargo -/-> salario: dos meseros ganan distinto, ver consulta B1),
--        y nombre/fch_ingreso no dependen de ningun otro atributo no primo.
--   BCNF: SI. El unico determinante es id_empleado, que es la clave.
--
-- empleado_telefono
--   PK: (id_empleado, telefono).
--   DF: solo las triviales; todos sus atributos forman la clave.
--   3FN: no hay atributos no primos. Resuelve el atributo multivaluado "telefono"
--        de empleado, que violaria 1FN si estuviera en la misma tabla.
--   BCNF: SI (no hay DF no triviales).
--
-- mesero
--   PK: id_empleado (tambien FK a empleado).
--   DF: id_empleado -> porcentaje_propinas.
--   3FN: un unico atributo no primo que depende directamente de la clave.
--   BCNF: SI. El determinante es la clave.
--
-- cocinero
--   PK: id_empleado (FK a empleado).
--   DF: id_empleado -> especialidad.
--   3FN: un unico atributo no primo que depende directamente de la clave.
--   BCNF: SI.
--
-- administrador
--   PK: id_empleado (FK a empleado).
--   DF: id_empleado -> nivel_permiso.
--   3FN: un unico atributo no primo que depende directamente de la clave.
--   BCNF: SI.
--
-- cliente
--   PK: id_cliente.  CK: email (UNIQUE; puede ser NULL).
--   DF: id_cliente -> nombre, telefono, email, direccion;  email -> id_cliente
--       (para los emails no nulos).
--   3FN: nombre, telefono y direccion dependen de la clave. telefono y direccion no
--        determinan a ningun otro atributo (dos clientes pueden compartirlos).
--   BCNF: SI. Los determinantes id_cliente y email son claves candidatas.
--
-- mesa
--   PK: id_mesa.  CK: numero (UNIQUE).
--   DF: id_mesa -> numero, capacidad, ubicacion, estado;  numero -> id_mesa y los demas.
--   3FN: capacidad, ubicacion y estado dependen de la clave; capacidad no determina
--        ubicacion ni estado (mesas distintas comparten capacidad).
--   BCNF: SI. Los determinantes id_mesa y numero son claves candidatas.
--
-- reserva
--   PK: id_reserva.
--   DF: id_reserva -> id_cliente, id_mesa, fecha, hora, hora_fin, cant_personas, estado.
--   3FN: la clave es simple. Ningun atributo no primo determina a otro: hora no
--        determina hora_fin (la duracion varia) y (id_mesa, fecha, hora) no es clave
--        porque una mesa puede tener varias reservas canceladas a la misma hora.
--   BCNF: SI. Solo id_reserva es determinante.
--
-- categoria
--   PK: id_categoria.  CK: nombre (UNIQUE).
--   DF: id_categoria -> nombre;  nombre -> id_categoria.
--   3FN: sin atributos no primos.
--   BCNF: SI.
--
-- producto
--   PK: id_producto.
--   DF: id_producto -> nombre, precio, tiempo_preparacion, disponible, id_categoria.
--   3FN: el nombre de la categoria NO se guarda aqui (esta en categoria), lo que evita
--        la dependencia transitiva id_producto -> id_categoria -> nombre_categoria.
--        nombre no es unico, por lo que no determina a los demas atributos.
--   BCNF: SI. Solo id_producto es determinante.
--
-- ingrediente
--   PK: id_ingrediente.  CK: nombre (UNIQUE).
--   DF: id_ingrediente -> nombre, unidad_medida;  nombre -> id_ingrediente, unidad_medida.
--   3FN: unidad_medida depende de la clave (de cualquiera de las dos claves candidatas).
--   BCNF: SI. Los determinantes son claves candidatas.
--
-- producto_ingrediente
--   PK: (id_producto, id_ingrediente).
--   DF: (id_producto, id_ingrediente) -> cantidad_necesaria.
--   3FN y 2FN: cantidad_necesaria depende de la clave COMPLETA (la cantidad que se
--        necesita depende de la pareja producto-ingrediente, no de uno solo).
--   BCNF: SI.
--
-- pedido
--   PK: id_pedido.
--   DF: id_pedido -> id_cliente, id_mesa, id_empleado_registra, cant_personas,
--       fecha_hora, estado.
--   3FN: el subtotal NO se almacena (se calcula en la vista v_pedido_resumen), por lo
--        que no existe la dependencia derivada id_pedido -> subtotal desde item_pedido.
--        Los datos del cliente o de la mesa se obtienen por JOIN, no se repiten aqui.
--   BCNF: SI. Solo id_pedido es determinante.
--
-- item_pedido
--   PK: (id_pedido, numero_linea).
--   DF: (id_pedido, numero_linea) -> id_producto, cantidad, precio_unitario.
--   2FN: id_producto, cantidad y precio_unitario dependen de la clave completa (la
--        linea), no solo de id_pedido.
--   3FN: precio_unitario NO depende de id_producto (id_producto -/-> precio_unitario):
--        es el precio historico en el momento de la venta, que puede diferir del
--        precio actual de producto.precio (ver consulta B2). Por eso no es una
--        dependencia transitiva.
--   BCNF: SI. Solo (id_pedido, numero_linea) es determinante.
--
-- atencion
--   PK: id_atencion.
--   DF: id_atencion -> id_empleado, id_pedido, fch_hora_de_atencion.
--   3FN: la clave es simple y ningun atributo no primo determina a otro.
--   BCNF: SI. Solo id_atencion es determinante.
--
-- prepara
--   PK: (id_empleado, id_pedido).
--   DF: (id_empleado, id_pedido) -> cantidad_platos.
--   3FN y 2FN: cantidad_platos depende de la pareja cocinero-pedido completa.
--   BCNF: SI.
--
-- CONCLUSION: las 17 tablas cumplen 1FN, 2FN, 3FN y BCNF. No hay ninguna tabla en 3FN
-- que incumpla BCNF, asi que no se requiere descomposicion adicional. En las tablas
-- con dos claves candidatas (cargo, cliente, mesa, categoria, ingrediente) las
-- dependencias entre claves no violan BCNF, porque ambos determinantes son superclaves.

-- ============================================================
-- PARTE 2. Verificacion de las DF contra los datos
-- ============================================================
-- Una DF X -> Y se cumple en los datos si cada valor de X tiene un unico valor de Y.
-- Cada consulta devuelve las violaciones: 0 filas = la dependencia se cumple.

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
