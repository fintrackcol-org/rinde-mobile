# PUB-6 — Textos de Google Play y App Store

Sprint S1 · Responsable: Julián · 14 de diciembre de 2026 · Para revisión

## Ficha seleccionada — prueba cerrada

Ficha en español para la prueba cerrada, según la decisión de producto. Confirmar las funciones en el binario que se distribuirá antes de enviar a las tiendas.

### Google Play

Nombre: Rinde

Descripción breve: Organiza tus cuotas, registra gastos y mira cuánto puedes gastar.

Descripción completa:

¿Tienes cuotas, tarjeta y la plata justa? Rinde te ayuda a organizar tus finanzas personales y a entender cuánto puedes gastar hasta tu próximo ingreso, teniendo en cuenta tus pagos.

Registra ingresos y gastos con texto o voz. Lleva el control de tus deudas, cuotas y tarjetas. Revisa tus presupuestos, tus próximos pagos y el avance de tus metas de ahorro.

Consulta tus movimientos y conoce cómo va tu plata. Rinde no se conecta a tu banco: tú anotas lo que entra y sale.

Rinde no presta ni guarda tu plata. Es una herramienta para organizar tus finanzas personales.

### App Store

Nombre: Rinde

Subtítulo: Tu plata y tus cuotas

Texto promocional: ¿Cuotas, tarjeta y la plata justa? Organiza tus pagos y registra lo que entra y sale para saber cuánto puedes gastar.

Descripción completa:

¿Tienes cuotas, tarjeta y la plata justa? Rinde te ayuda a organizar tus finanzas personales y a entender cuánto puedes gastar hasta tu próximo ingreso, teniendo en cuenta tus pagos.

Registra ingresos y gastos con texto o voz. Lleva el control de tus deudas, cuotas y tarjetas. Revisa tus presupuestos, tus próximos pagos y el avance de tus metas de ahorro.

Consulta tus movimientos y conoce cómo va tu plata. Rinde no se conecta a tu banco: tú anotas lo que entra y sale.

Rinde no presta ni guarda tu plata. Es una herramienta para organizar tus finanzas personales.

Términos de uso: https://www.rindecol.online/terminos
Política de privacidad: https://www.rindecol.online/privacidad

Palabras clave: gastos,ahorro,deudas,tarjetas,presupuesto,ingresos,metas,pagos,finanzas


## Metadatos

- Correo de soporte Google Play: rindeoficial@gmail.com
- URL de soporte Apple: https://www.rindecol.online
- Privacidad: https://www.rindecol.online/privacidad
- Términos: https://www.rindecol.online/terminos

## Validación de longitudes

| Campo | Ficha seleccionada | Máximo |
|---|---:|---:|
| Nombre (ambas) | 5 | 30 |
| Descripción breve Play | 65 | 80 |
| Descripción completa Play | 570 | 4000 |
| Subtítulo Apple | 21 | 30 |
| Promocional Apple | 117 | 170 |
| Descripción Apple con enlaces | 688 | 4000 |
| Keywords Apple (ASCII bytes) | 71 | 100 |

Conteo de caracteres del texto, incluyendo enlaces en Apple; palabras clave ASCII (bytes = caracteres). No se probó consola ni build; repetir al editar. No se promete ahorro, no hay precios, competidores o fotos por WhatsApp.

## Alternativas y justificación

1. Ficha conservadora para prueba cerrada: elegida y confirmada por el socio, reduce riesgo de afirmar funciones inexistentes; requiere confirmar binario.
2. Ficha para lanzamiento 1.0: descartada para esta entrega; sus funciones futuras requieren implementación y validación.
3. Un texto único con prestaciones futuras: descartado; confunde planificación y realidad. Se descarta también centrar el mensaje en ingresos variables (README antiguo) o IA.


## Fuentes

- Visión Rinde 1.0, propuesta Rinde + Rin v3, contratos v3.3 y reglas de tiendas y suscripciones (documentación del equipo).
- [Seguimiento móvil](https://github.com/fintrackcol-org/rinde-mobile/blob/main/docs/SEGUIMIENTO.md).
- [Requisitos de Google Play](https://support.google.com/googleplay/android-developer/answer/9859152).
- [Información de versión de Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/).

## Pendientes de revisión

- Validar funciones en el binario objetivo y campos en las consolas; no se han probado las consolas ni el binario.
- Agregar y comprobar contacto visible en la web de soporte antes del envío a Apple. Pipe actualizará los términos de suscripción; revisar enlaces y licencia con responsables.
- Revisión de David, Ricardo y Nicolás. No se ha publicado ninguna ficha en las tiendas.
