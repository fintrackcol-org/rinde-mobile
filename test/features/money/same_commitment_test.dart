import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/money/application/money_writer.dart';
import 'package:rinde_mobile/features/money/data/money_models.dart';

void main() {
  const netflix = Commitment(
    id: 'n',
    name: 'Netflix',
    amount: 38900,
    dayOfMonth: 5,
    reminder: (daysBefore: [1], time: null, channel: 'whatsapp'),
  );

  test('un pago en duda donde solo cambió el aviso no se da por guardado si el aviso no llegó', () {
    final changed = {
      ...commitmentBody(netflix),
      'reminder': {
        'daysBefore': [3],
        'time': null,
        'channel': 'whatsapp',
      },
    };
    expect(sameCommitment(netflix, changed), isFalse);
    expect(
      sameCommitment(netflix, {...commitmentBody(netflix), 'reminder': reminderJson(netflix.reminder!)}),
      isTrue,
    );
    // Sin aviso en el cuerpo (revisar un conflicto) no se mira.
    expect(sameCommitment(netflix, commitmentBody(netflix)), isTrue);
    const none = Commitment(id: 'n', name: 'Netflix', amount: 38900, dayOfMonth: 5);
    expect(sameCommitment(none, {...commitmentBody(none), 'reminder': null}), isTrue);
    expect(sameCommitment(none, changed), isFalse);
  });
}
