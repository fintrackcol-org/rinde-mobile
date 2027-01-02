/// Respuesta de `GET /lessons/next` con L01, copiada del contrato B11-1 (docs/contratos/lecciones.md §4.1 de
/// fintrack). Las cifras y el nombre son inventados. Cada llamada da una copia: las pruebas la dañan.
Map<String, dynamic> l01Response() => <String, dynamic>{
  'leccion': {
    'id': 'L01',
    'version': 1,
    'idioma': 'es',
    'pilar': 'deuda',
    'titulo': 'Pagar una parte también cuenta',
    'duracion_s': 60,
    'por_que':
        'Pagaste una parte de tu tarjeta Visa de ejemplo: \$ 120.000 de \$ 300.000. Faltan \$ 180.000.',
    'rin': {'emocion': 'pensativo', 'gesto': 'asentir'},
    'concepto': {'texto': 'Lo que queda sin pagar puede seguir sumando intereses.'},
    'explicacion': [
      'Pagar una parte baja lo que debes. Eso ya es un avance.',
      'Lo que falta sigue pendiente. Si tu deuda cobra intereses, se calculan sobre eso. Y si fue menos del mínimo, también pueden cobrarte mora.',
      'Cuando se paga solo el mínimo mes a mes, la deuda dura más y termina costando más.',
    ],
    'ejercicio': {
      'tipo': 'prediccion',
      'pregunta': 'Dos personas deben lo mismo, con la misma tasa de interés y sin compras nuevas. Una paga siempre el mínimo y la otra paga más. ¿Quién termina primero?',
      'opciones': [
        {'id': 'a', 'texto': 'La que paga el mínimo'},
        {'id': 'b', 'texto': 'La que paga más'},
        {'id': 'c', 'texto': 'Las dos al tiempo'},
      ],
      'correcta': 'b',
    },
    'retroalimentacion': {
      'acierto': 'Eso es. Cada peso de más baja la deuda y los intereses que vienen.',
      'desacierto': 'Termina primero la que paga más: debe menos cada mes y le cobran menos intereses.',
    },
    'accion': {
      'texto': 'Ver lo que falta',
      'ruta': '/app/tarjetas/00000000-0000-4000-8000-000000000001',
      'hecha_cuando': 'abrir',
    },
    'comprension': {
      'pregunta': '¿Qué pasa si pagas solo el mínimo todos los meses?',
      'opciones': [
        {'id': 'a', 'texto': 'La deuda se acaba más rápido'},
        {'id': 'b', 'texto': 'Pagas más intereses en total'},
        {'id': 'c', 'texto': 'No cambia nada'},
      ],
      'correcta': 'b',
      'acierto': 'Así es. La deuda dura más y cuesta más.',
      'desacierto': 'Pagas más intereses en total, porque la deuda dura más tiempo.',
    },
    'fuentes': [
      {
        'titulo': 'El Espectador: cómo leer la factura de la tarjeta de crédito',
        'url': 'https://www.elespectador.com/economia/como-leer-la-factura-de-la-tarjeta-de-credito-article-753275/',
        'revisada': '2026-12-30',
      },
      {
        'titulo': 'Portafolio: consecuencias de pagar menos del mínimo de la tarjeta de crédito',
        'url': 'https://www.portafolio.co/economia/finanzas/cuidado-pagar-menos-del-minimo-en-su-tarjeta-de-credito-trae-consecuencias-graves-641163',
        'revisada': '2026-12-30',
      },
    ],
  },
};

Map<String, dynamic> l01Json() => l01Response()['leccion'] as Map<String, dynamic>;
