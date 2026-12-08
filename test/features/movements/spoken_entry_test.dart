import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/movements/domain/spoken_entry.dart';

/// Las mismas pruebas de lib/voiceEntry.test.js de la web: la app entiende lo mismo que la web y
/// que WhatsApp.
SpokenEntry p(String text, {DateTime? now, bool small = true, String received = 'Pago recibido'}) =>
    parseSpokenEntry(
      text,
      now: now ?? DateTime(2026, 10, 28, 15, 30),
      smallMeansThousands: small,
      receivedLabel: received,
    );

const _gasto = MovementType.expense;
const _ingreso = MovementType.income;

void main() {
  test('entiende el monto con "mil", "k" o separadores de miles', () {
    expect((p('almuerzo 15 mil').amount, p('almuerzo 15 mil').description), (15000, 'Almuerzo'));
    expect((p('taxi 12k').amount, p('taxi 12k').description), (12000, 'Taxi'));
    expect((p('netflix 26.900').amount, p('netflix 26.900').description), (26900, 'Netflix'));
    expect((p(r'$45.900 en Éxito').amount, p(r'$45.900 en Éxito').description), (45900, 'Éxito'));
  });

  test('"hice" + monto es lo que ganó; "hice mercado" sigue siendo gasto (FT-0038)', () {
    final a = p('hice 38 mil');
    expect((a.type, a.amount, a.description), (_ingreso, 38000, 'Pago recibido'));
    final b = p('hoy me hice 40.000 en domicilios');
    expect((b.type, b.amount, b.description), (_ingreso, 40000, 'Domicilios'));
    final c = p('hice mercado 80 mil');
    expect((c.type, c.description), (_gasto, 'Hice mercado'));
  });

  test('al escribir en Anotar solo un verbo lo vuelve ingreso; los sustantivos cuentan al dictar', () {
    SpokenEntry typed(String text) =>
        parseSpokenEntry(text, now: DateTime(2026, 10, 28), nounsMeanIncome: false);
    for (final text in [
      'Prima del seguro de la moto 80 mil',
      'Sueldo de la empleada',
      'Ingreso al parque',
      'primaria',
    ]) {
      expect((typed(text).type, typed(text).incomeCue), (_gasto, null), reason: text);
    }
    expect(
      (typed('me pagaron 300 mil').type, typed('me pagaron 300 mil').incomeCue),
      (_ingreso, 'me pagaron'),
    );
    expect((p('sueldo 2 millones').type, p('sueldo 2 millones').incomeCue), (_ingreso, 'sueldo'));
    expect(p('hice 38 mil').incomeCue, 'hice');
  });

  test('acepta millones con coma o punto decimal', () {
    expect(p('me pagaron 1,2 millones').amount, 1200000);
    expect(p('me pagaron 1.2 millones').amount, 1200000);
  });

  test('entiende las formas colombianas de decir plata', () {
    final a = p('medio palo de arriendo');
    expect((a.amount, a.description), (500000, 'Arriendo'));
    final b = p('15 lucas el corrientazo');
    expect((b.amount, b.description), (15000, 'Corrientazo'));
    expect(p('una luca de chicle').amount, 1000);
  });

  test('marca como ingreso lo que entró y como gasto lo demás', () {
    expect(p('me pagaron 1,2 millones').type, _ingreso);
    expect(p('almuerzo 15 mil').type, _gasto);
  });

  test('entiende otras formas de decir que entró plata', () {
    final a = p('me entraron 15palos de un trabajo');
    expect((a.type, a.amount, a.description), (_ingreso, 15000000, 'Un trabajo'));
    for (final text in [
      'me entró 200 mil',
      'gané 500 mil',
      'cobré 80 mil',
      'me transfirieron 50 mil',
      'me depositaron 50 mil',
      'me giraron 50 mil',
      'me abonaron 50 mil',
      'me devolvieron 20 mil',
    ]) {
      expect((p(text).type, p(text).description), (_ingreso, 'Pago recibido'), reason: text);
    }
  });

  test('no confunde con un ingreso lo que le cobraron al usuario', () {
    expect(p('me cobraron 80 mil de la tarjeta').type, _gasto);
    expect(p('me llegó la factura de 80 mil').type, _gasto);
  });

  test('reconoce las palabras con tilde ("recibí")', () {
    final a = p('recibí 300 mil de mi mamá');
    expect((a.type, a.amount, a.description), (_ingreso, 300000, 'Mi mamá'));
  });

  test('con una cantidad ofrece el precio y el total, y conserva la cantidad en la descripción', () {
    final a = p('2 almuerzos de 12 mil');
    expect(
      (a.type, a.amount, a.options.join(','), a.description, a.ambiguous),
      (_gasto, 12000, '12000.0,24000.0', '2 almuerzos', true),
    );
    expect(p('3 empanadas a 2 mil').options, [2000, 6000]);
  });

  test('si el dictado se come el "mil", un número pequeño al final se toma como miles', () {
    final a = p('3 almuerzos de 15');
    expect((a.amount, a.options.join(','), a.description), (15000, '15000.0,45000.0', '3 almuerzos'));
    expect(p('almuerzo 15').amount, 15000);
    expect(p('2 almuerzos').amount, 2);
    expect(p('propina 500').amount, 500);
  });

  test('entiende la cantidad dicha con palabras ("tres almuerzos")', () {
    final a = p('tres almuerzos de 15');
    expect((a.amount, a.options.join(','), a.description), (15000, '15000.0,45000.0', 'Tres almuerzos'));
    expect(p('dos empanadas a 2 mil').options, [2000, 4000]);
    expect(p('pasaje dos mil 500').options, [500]);
  });

  test('no multiplica el "mil" repetido ("30.000mil") ni cuenta "mil pesos" como otro monto', () {
    final a = p('almuerzo 30.000mil pesos');
    expect((a.amount, a.options.join(',')), (30000, '30000.0'));
    final b = p(
      '15 almuerzos a doña pepita el 08 de octubre de 30.000mil pesos',
      now: DateTime(2026, 10, 29),
    );
    expect(
      (b.amount, b.options.join(','), b.description, b.date),
      (30000, '30000.0,450000.0', '15 almuerzos a doña pepita', '2026-10-08'),
    );
    expect(p('propina mil pesos').amount, 1000);
  });

  test('con "10 mil pesos" y "cada uno" también ofrece el total', () {
    final a = p('Compré 15 almuerzos y cada uno me costó 10 mil pesos.');
    expect((a.amount, a.options.join(','), a.description), (10000, '10000.0,150000.0', '15 almuerzos'));
    expect(p('3 empanadas, cada una a 2 mil pesos').options, [2000, 6000]);
  });

  test('no ofrece total si la cantidad es mayor que 20', () {
    final a = p('50 almuerzos de 12 mil');
    expect((a.options.join(','), a.ambiguous), ('12000.0', true));
  });

  test('sin monto devuelve null y deja la descripción', () {
    final a = p('almuerzo');
    expect((a.amount, a.options.join(','), a.description), (null, '', 'Almuerzo'));
    final b = p('');
    expect((b.amount, b.options.join(','), b.description), (null, '', ''));
  });

  test('acepta miles con coma y decimales con punto', () {
    expect(p('carro 1,500,000').amount, 1500000);
    expect(p('uber 1500.50').amount, 1500.5);
  });

  test('descarta montos por encima del máximo que acepta la API en vez de recortarlos', () {
    expect(p('casa 20000000000').amount, isNull);
  });

  test('limpia lo que escribe Whisper: punto final y "un millón 200 mil"', () {
    final a = p('Ayer gasté 15 mil pesos en el almuerzo.');
    expect((a.amount, a.description), (15000, 'Almuerzo'));
    final b = p('Me pagaron un millón 200 mil.');
    expect((b.type, b.amount, b.description), (_ingreso, 1200000, 'Pago recibido'));
    expect(p('arriendo 1 millón 350 mil').amount, 1350000);
  });

  group('fecha dicha (miércoles 28 de octubre de 2026)', () {
    test('sin fecha es hoy, y se sabe que no se dijo', () {
      final a = p('almuerzo 15 mil');
      expect((a.date, a.dateSaid), ('2026-10-28', false));
    });

    test('"el 12 de octubre" es la fecha y su número no se toma como cantidad', () {
      final a = p('el 12 de octubre gaste 15.000 en el almuerzo');
      expect(
        (a.date, a.dateSaid, a.amount, a.options.join(','), a.description, a.ambiguous),
        ('2026-10-12', true, 15000, '15000.0', 'Almuerzo', false),
      );
    });

    test('entiende ayer, antier, "hace tres días" y el día de la semana', () {
      expect((p('ayer taxi 12 mil').date, p('ayer taxi 12 mil').description), ('2026-10-27', 'Taxi'));
      expect(p('antier almuerzo 15 mil').date, '2026-10-26');
      expect(p('hace tres días gasolina 50 mil').date, '2026-10-25');
      expect(
        (p('el lunes mercado 80 mil').date, p('el lunes mercado 80 mil').description),
        ('2026-10-26', 'Mercado'),
      );
      expect(p('el miércoles cine 20 mil').date, '2026-10-28');
    });

    test(
      'entiende semanas: «la semana pasada», «hace N semanas» y «el miércoles pasado» dicho un miércoles',
      () {
        expect(
          (p('la semana pasada mercado 80 mil').date, p('la semana pasada mercado 80 mil').description),
          ('2026-10-21', 'Mercado'),
        );
        expect(p('hace una semana cine 20 mil').date, '2026-10-21');
        expect(p('hace 2 semanas gasolina 50 mil').date, '2026-10-14');
        // Hoy es miércoles: «pasado» es el de hace una semana; sin «pasado», hoy.
        expect(p('el miércoles pasado cine 20 mil').date, '2026-10-21');
        expect(p('el pasado miércoles cine 20 mil').date, '2026-10-21');
        expect(p('el lunes pasado mercado 80 mil').date, '2026-10-26');
        expect(
          (
            p('el lunes de la semana pasada mercado 80 mil').date,
            p('el lunes de la semana pasada mercado 80 mil').description,
          ),
          ('2026-10-19', 'Mercado'),
        );
        expect(p('el domingo de la semana pasada cine 20 mil').date, '2026-10-25');
      },
    );

    test('nunca da una fecha futura', () {
      expect(p('el 20 de diciembre regalos 100 mil').date, '2025-12-20');
      expect((p('el 30 cine 20 mil').date, p('el 30 cine 20 mil').amount), ('2026-09-30', 20000));
    });

    test('"el 15 mil" es un monto, no un día', () {
      expect((p('almuerzo el 15 mil').date, p('almuerzo el 15 mil').amount), ('2026-10-28', 15000));
    });
  });

  test('números pegados a letras no son el monto: son parte del nombre', () {
    final a = p('Netflix 4K 26 mil', now: DateTime(2026, 11, 17));
    expect((a.amount, a.description), (26000, 'Netflix 4K'));
    expect(p('C1 taxi', now: DateTime(2026, 11, 17)).amount, isNull);
  });

  test('relleno solo en los bordes: quita verbos y artículos del principio y del final', () {
    String d(String t) => p(t, now: DateTime(2026, 11, 17)).description;
    expect(d('pagué el arriendo 900 mil'), 'Arriendo');
    expect(d('almuerzo con el equipo 20 mil'), 'Almuerzo con el equipo');
    expect(d('gasté 20 mil en el mercado'), 'Mercado');
    expect(d('2 almuerzos de 12 mil'), '2 almuerzos');
  });

  group('en inglés y portugués', () {
    SpokenEntry usd(String t) =>
        p(t, now: DateTime(2026, 11, 17), small: false, received: 'Payment received');

    test('en dólares un número pequeño es el monto, con centavos', () {
      expect(
        (usd('coffee 4.50').type, usd('coffee 4.50').amount, usd('coffee 4.50').description),
        (_gasto, 4.5, 'Coffee'),
      );
      expect((usd('lunch 15').amount, usd('lunch 15').description), (15, 'Lunch'));
    });

    test('reconoce ingresos, unidades y fechas', () {
      final a = usd('got paid 1.2 million yesterday');
      expect(
        (a.type, a.amount, a.description, a.date),
        (_ingreso, 1200000, 'Payment received', '2026-11-16'),
      );
      final b = usd('I spent 20 on the groceries');
      expect((b.type, b.amount, b.description), (_gasto, 20, 'Groceries'));
      final c = usd('made 40');
      expect((c.type, c.amount), (_ingreso, 40));
      final e = p('recebi 3 mil ontem', now: DateTime(2026, 11, 17));
      expect((e.type, e.amount, e.date), (_ingreso, 3000, '2026-11-16'));
    });
  });
}
