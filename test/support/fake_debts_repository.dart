import 'package:rinde_mobile/features/auth/data/auth_models.dart' show ContractException;
import 'package:rinde_mobile/features/debts/data/debt_models.dart';
import 'package:rinde_mobile/features/debts/data/debts_repository.dart';

/// Repositorio de cuentas con respuestas a la medida. Guarda cada llamada con lo enviado.
class FakeDebtsRepository implements DebtsRepository {
  final calls = <String>[];
  final bodies = <Map<String, dynamic>>[];

  /// `Idempotency-Key` de cada `create`.
  final createKeys = <String?>[];

  /// La cabecera `Idempotency-Key` de cada abono.
  final payKeys = <String?>[];

  Future<DebtsList> Function() onList = () async => const DebtsList(items: [], receivable: 0, payable: 0);
  Future<void> Function(Map<String, dynamic> body) onCreate = (body) async {};
  Future<void> Function(String id, Map<String, dynamic> body) onUpdate = (id, body) async {};
  Future<void> Function(String id) onDelete = (id) async {};
  Future<void> Function(String id, bool createTransaction) onSettle = (id, createTransaction) async {};
  Future<void> Function(String id, num amount, String date, bool createTransaction) onPay = (
    id,
    amount,
    date,
    createTransaction,
  ) async {};

  /// Lo que responden crear, abonar y saldar después de su `on…`. null = una respuesta 2xx ilegible,
  /// que el escritor da por hecha sin cifras.
  (Debt, String?)? created;
  (Debt, String?)? paid;
  Debt? settled;

  Future<Debt> Function(String id, String paymentId) onDeletePayment = (id, paymentId) async =>
      throw UnimplementedError(paymentId);

  int count(String call) => calls.where((c) => c == call || c.startsWith('$call ')).length;

  @override
  bool get isDemo => false;

  @override
  Future<DebtsList> list() {
    calls.add('list');
    return onList();
  }

  @override
  Future<(Debt, String?)> create(Map<String, dynamic> body, {String? idempotencyKey}) async {
    calls.add('create');
    bodies.add(body);
    createKeys.add(idempotencyKey);
    await onCreate(body);
    return created ?? (throw const ContractException('sin cuerpo'));
  }

  @override
  Future<void> update(String id, Map<String, dynamic> body) {
    calls.add('update $id');
    bodies.add(body);
    return onUpdate(id, body);
  }

  @override
  Future<void> delete(String id) {
    calls.add('delete $id');
    return onDelete(id);
  }

  @override
  Future<Debt> settle(String id, {required bool createTransaction}) async {
    calls.add('settle $id');
    bodies.add({'createTransaction': createTransaction});
    await onSettle(id, createTransaction);
    return settled ?? (throw const ContractException('sin cuerpo'));
  }

  @override
  Future<(Debt, String?)> pay(
    String id, {
    required num amount,
    required String date,
    required bool createTransaction,
    String? idempotencyKey,
  }) async {
    calls.add('pay $id');
    payKeys.add(idempotencyKey);
    bodies.add({'amount': amount, 'date': date, 'createTransaction': createTransaction});
    await onPay(id, amount, date, createTransaction);
    return paid ?? (throw const ContractException('sin cuerpo'));
  }

  @override
  Future<Debt> deletePayment(String id, String paymentId) {
    calls.add('deletePayment $id $paymentId');
    return onDeletePayment(id, paymentId);
  }
}
