# Correcciones funcionales y UI/UX (diciembre 2026)

Plan de 9 puntos que pasó David el 3-dic-2026. Se trabaja un punto a la vez y cada uno espera su aprobación.

| # | Punto | Estado | Nota |
|---|-------|--------|------|
| 1 | Frecuencias de pago (semanal, quincenal, mensual, única) | Pendiente de aprobación | Implementado y probado en local; falta subir las ramas, QA y el celular |
| 2 | Cuotas con más de dos cifras | Pendiente | `debt_sheet.dart` tiene maxLength 2 |
| 3 | Máximo de 60 cuotas | Pendiente | Tope 2..60 en la app, el validador, la base (CHECK) y la demo |
| 4 | Herramientas centralizadas en Planear | Pendiente | |
| 5 | Auditoría de usabilidad | Pendiente | |
| 6 | Términos y privacidad | Pendiente | No se modifica nada sin aprobación expresa |
| 7 | Formulario: fecha visible y sin Kakeibo | Pendiente | |
| 8 | Kakeibo y reflexión después de guardar | Pendiente | |
| 9 | Sistema de confirmaciones | Pendiente | |

Estados posibles: Pendiente · En análisis · En implementación · En validación · Pendiente de aprobación · Completado · Bloqueado.

## Punto 1: diagnóstico (3-dic)

**Cómo funciona hoy**
- Un pago fijo es «día del mes (1-31)», con frecuencia mensual o anual.
  - Tabla `compromisos`: `frecuencia VARCHAR(8)`, con un CHECK que solo permite mensual o anual.
- Bienvenida: el servidor guarda solo el nombre, el monto y el día (`saveWelcome`), así que todo queda mensual.
- Se da por pagado con cualquier gasto del mes que lleve el nombre del pago (`isPaymentOf`). No sirve con varios pagos en el mismo mes.
- Las deudas ya manejan cuotas semanales, quincenales (cada 15 días corridos) y mensuales, y también pago único («De una vez»). Lo hacen en `debt-schedule.js` y en `debt_schedule.dart`.
- Ningún dato une un pago fijo «Cuota» con una deuda:
  - el calendario y la liquidez restan las dos cosas;
  - «Mi plata» (disponible, días de cobertura y presupuesto diario) no resta las deudas.

**Decisiones (David, 3-dic):** las dos quincenas con nombre claro; preguntar por la «Cuota» al crear la deuda; Mi plata resta las cuotas de deudas; migración aprobada, primero en QA.

**Implementado (3-dic, ramas `feat/pagos-frecuencias` en fintrack y rinde, sin commit):**
- Pagos fijos: Cada mes, Dos veces al mes (15 y 30), Cada 15 días, Cada semana, Una vez al año, Una sola vez.
- Parche `041_compromisos_frecuencias`, no destructivo: columnas `fecha_inicio` y `dia_mes_2`, y `frecuencia VARCHAR(12)`.
- Pagado por cobro, no por mes. Calendario, liquidez, avisos y Mi plata usan una sola función de cobros.
- Mi plata resta las cuotas de deudas (`pendingDebts`); el abono no cuenta como gasto del día.
- Al crear una deuda en cuotas, la casilla quita la «Cuota» de Pagos fijos (`replacesCommitmentId`).
- En deudas, «Cada quincena» pasa a llamarse «Cada 15 días».
- «Pagos del mes» nombra las cuotas de Cuentas bajo los totales, para que cuadre con lo apartado en el Inicio.

**Pruebas:** servidor 766/766 y app 1957/1957, en una base local desechable; recorrido completo en el emulador contra el servidor local.

**Riesgo operativo:** después de desplegar el 041 no se puede volver a una versión anterior con «Rollback» de Render: la 030 vieja vuelve a poner el CHECK de solo mensual/anual. Si algo falla, se revierte con un commit nuevo.
