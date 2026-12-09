# Dependencias funcionales y normalización

Base de datos del Sistema de Gestión de Restaurante (esquema de `sql/Entrega2/001- esquema base.sql`).
Este documento completa la *Auditoría de normalización* de la Entrega 2: allí las dependencias quedaron
"por confirmar"; aquí se declaran, se verifican con consultas (`sql/Entrega3/007-Dependencias funcionales.sql`)
y se justifica la forma normal de cada tabla.

## 1. Dependencias funcionales por tabla

Notación: `X → Y` significa que cada valor de X determina un único valor de Y. `{...}` = clave candidata.

| Tabla | Claves candidatas | Dependencias funcionales | Forma normal |
|---|---|---|---|
| cargo | {id_cargo}, {nombre} | id_cargo → nombre; nombre → id_cargo | BCNF |
| empleado | {id_empleado} | id_empleado → nombre, fch_ingreso, salario, id_cargo | BCNF |
| empleado_telefono | {id_empleado, telefono} | (solo clave; sin atributos no clave) | BCNF |
| mesero | {id_empleado} | id_empleado → porcentaje_propinas | BCNF |
| cocinero | {id_empleado} | id_empleado → especialidad | BCNF |
| administrador | {id_empleado} | id_empleado → nivel_permiso | BCNF |
| cliente | {id_cliente}, {email} | id_cliente → nombre, telefono, email, direccion; email → id_cliente | BCNF |
| mesa | {id_mesa}, {numero} | id_mesa → numero, capacidad, ubicacion, estado; numero → id_mesa | BCNF |
| reserva | {id_reserva} | id_reserva → id_cliente, id_mesa, fecha, hora, hora_fin, cant_personas, estado | BCNF |
| categoria | {id_categoria}, {nombre} | id_categoria → nombre; nombre → id_categoria | BCNF |
| producto | {id_producto} | id_producto → nombre, precio, tiempo_preparacion, disponible, id_categoria | BCNF |
| ingrediente | {id_ingrediente}, {nombre} | id_ingrediente → nombre, unidad_medida; nombre → id_ingrediente | BCNF |
| producto_ingrediente | {id_producto, id_ingrediente} | (id_producto, id_ingrediente) → cantidad_necesaria | BCNF |
| pedido | {id_pedido} | id_pedido → id_cliente, id_mesa, id_empleado_registra, cant_personas, fecha_hora, estado | BCNF |
| item_pedido | {id_pedido, numero_linea} | (id_pedido, numero_linea) → id_producto, cantidad, precio_unitario | BCNF |
| atencion | {id_atencion} | id_atencion → id_empleado, id_pedido, fch_hora_de_atencion | BCNF |
| prepara | {id_empleado, id_pedido} | (id_empleado, id_pedido) → cantidad_platos | BCNF |

Todas las dependencias tienen como determinante una superclave, por lo que cada tabla cumple **BCNF**
(y por tanto 3FN, 2FN y 1FN).

## 2. Dependencias que NO existen (y por qué importa)

- **id_cargo ↛ salario** (empleado): empleados con el mismo cargo tienen salarios distintos
  (por ejemplo, dos meseros con 1.800.000 y 1.850.000). Si el salario dependiera del cargo habría una
  dependencia transitiva y habría que mover el salario a `cargo`.
- **id_producto ↛ precio_unitario** (item_pedido): `precio_unitario` es el precio *al momento de la venta*.
  `producto.precio` puede cambiar después, y las ventas pasadas no deben cambiar. Por eso no es una
  dependencia (ni una redundancia) sino un dato histórico.
- **id_cliente ↛ id_mesa** (pedido): un cliente puede sentarse en mesas distintas.

## 3. Decisiones de diseño relacionadas con la normalización

| Decisión | Motivo |
|---|---|
| `empleado_telefono` como tabla aparte | El teléfono es multivaluado; guardarlo en `empleado` violaría 1FN. |
| Subtotal del pedido no se almacena; se calcula en la vista `v_pedido_resumen` | Almacenarlo crearía una dependencia derivada (subtotal depende de las líneas) y riesgo de inconsistencia. |
| `categoria` como tabla | Evita repetir el texto de la categoría en cada producto (anomalías de actualización). |
| Mesero / Cocinero / Administrador como subtipos con PK = FK a `empleado` | Cada atributo específico depende solo de `id_empleado`; no hay columnas nulas por rol. |
| `precio_unitario` en `item_pedido` | Desnormalización deliberada para conservar el histórico de precios (ver sección 2). |

## 4. Ejemplo paso a paso: de una tabla plana a las tablas del proyecto

### Tabla sin normalizar

`PEDIDO_PLANO(id_pedido, id_cliente, nombre_cliente, fecha_hora, productos)` con
`productos = "Bandeja paisa x2, Jugo de mango x2"` (varios valores en una celda).

### 1FN: un valor por celda

Una fila por línea de pedido:

`P1(id_pedido, numero_linea, id_producto, nombre_producto, id_categoria, nombre_categoria, cantidad, precio_unitario, id_cliente, nombre_cliente, fecha_hora)`

Dependencias:

- (id_pedido, numero_linea) → id_producto, cantidad, precio_unitario
- id_pedido → id_cliente, fecha_hora
- id_cliente → nombre_cliente
- id_producto → nombre_producto, id_categoria
- id_categoria → nombre_categoria

Clave: **{id_pedido, numero_linea}**. Comprobación por cierre de atributos:
`{id_pedido, numero_linea}⁺ = {id_pedido, numero_linea, id_producto, cantidad, precio_unitario, id_cliente, fecha_hora, nombre_cliente, nombre_producto, id_categoria, nombre_categoria}`,
es decir, todos los atributos.

### 2FN: quitar dependencias parciales

`id_pedido → id_cliente, fecha_hora` depende solo de una parte de la clave, y `id_producto → nombre_producto, id_categoria` depende de un atributo no clave (lo trata 3FN). Se separa:

- `pedido(id_pedido, id_cliente, nombre_cliente, fecha_hora)`
- `item_pedido(id_pedido, numero_linea, id_producto, nombre_producto, id_categoria, nombre_categoria, cantidad, precio_unitario)`

### 3FN: quitar dependencias transitivas

- En `pedido`: id_pedido → id_cliente → nombre_cliente  ⇒  `cliente(id_cliente, nombre_cliente, …)` y `pedido(id_pedido, id_cliente, fecha_hora)`.
- En `item_pedido`: id_producto → id_categoria → nombre_categoria  ⇒  `producto`, `categoria`.

### BCNF

Cada determinante de las tablas resultantes es superclave, que es el esquema final de `001- esquema base.sql`:

`cliente`, `pedido`, `item_pedido`, `producto`, `categoria` (más `mesa`, `empleado` y las demás).

La descomposición es **sin pérdida** (cada separación conserva la clave que permite reunir las tablas con un JOIN, ver `sql/Entrega3/006-Joins.sql`) y **conserva las dependencias** (cada dependencia queda dentro de una sola tabla).

## 5. Reglas de inferencia usadas (axiomas de Armstrong)

- Reflexividad: si Y ⊆ X entonces X → Y.
- Aumento: si X → Y entonces XZ → YZ.
- Transitividad: si X → Y y Y → Z entonces X → Z (por ejemplo, id_pedido → id_cliente → nombre_cliente).
