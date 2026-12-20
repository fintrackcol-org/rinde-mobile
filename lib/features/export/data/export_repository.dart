import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../home/data/home_models.dart' show readList, readMap, readMoney;

/// Formatos que arma el servidor, con el tipo del archivo para compartirlo.
enum ExportFormat {
  xlsx('Excel', '.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  pdf('PDF', '.pdf', 'application/pdf'),
  csv('CSV', '.csv', 'text/csv');

  const ExportFormat(this.label, this.extension, this.mime);
  final String label;
  final String extension;
  final String mime;
}

/// GET /reports/preview: las cifras que traerán los archivos, del mismo modelo del servidor.
class ReportPreviewData {
  const ReportPreviewData({
    required this.income,
    required this.expense,
    required this.balance,
    required this.count,
    required this.categories,
    required this.findings,
    this.saving = 0,
    this.granularity = 'day',
    this.points = const [],
    this.hasBudgets = false,
    this.csvColumns = const [],
    this.csvRows = const [],
    this.csvText = '',
  });

  factory ReportPreviewData.fromJson(Object? raw) {
    final json = readMap(raw);
    final totals = readMap(json['totals']);
    // La serie y el CSV son de las vistas previas por formato: si no llegan, esas partes salen vacías.
    Map<String, dynamic> optional(Object? v) => v is Map<String, dynamic> ? v : const {};
    List<Object?> list(Object? v) => v is List ? v : const [];
    final series = optional(json['series']);
    final csv = optional(json['csv']);
    return ReportPreviewData(
      income: readMoney(totals['income']) ?? 0,
      expense: readMoney(totals['expense']) ?? 0,
      balance: readMoney(totals['balance']) ?? 0,
      count: totals['count'] is int ? totals['count'] as int : 0,
      // Servidor viejo: sin ahorro, la vista previa queda como antes.
      saving: readMoney(totals['saving']) ?? 0,
      categories: [
        for (final c in readList(json['expenseByCategory']))
          if (c is Map && c['name'] is String && readMoney(c['amount']) != null)
            (name: c['name'] as String, amount: readMoney(c['amount'])!),
      ],
      findings: [
        for (final f in readList(json['insights']))
          if (f is Map && f['title'] is String && f['detail'] is String)
            (title: f['title'] as String, detail: f['detail'] as String),
      ],
      granularity: series['granularity'] is String ? series['granularity'] as String : 'day',
      points: [
        for (final p in list(series['points']))
          if (p is Map && p['label'] is String)
            (
              label: p['label'] as String,
              income: readMoney(p['income']) ?? 0,
              expense: readMoney(p['expense']) ?? 0,
              saving: readMoney(p['saving']) ?? 0,
            ),
      ],
      hasBudgets: json['hasBudgets'] == true,
      csvColumns: [for (final c in list(csv['columns'])) '$c'],
      csvRows: [
        for (final row in list(csv['rows']))
          if (row is List) [for (final cell in row) _cell(cell)],
      ],
      csvText: csv['text'] is String ? csv['text'] as String : '',
    );
  }

  /// Una celda del CSV como queda en el archivo: el monto sin «.0» y sin símbolos.
  static String _cell(Object? cell) => switch (cell) {
    null => '',
    final num n when n == n.truncate() => '${n.truncate()}',
    _ => '$cell',
  };

  final num income;
  final num expense;
  final num balance;
  final int count;

  /// Ahorro del periodo: va aparte de los gastos, pero ya está restado del balance.
  final num saving;

  /// Gastos por categoría, de mayor a menor.
  final List<({String name, num amount})> categories;

  /// «Lo que dicen tus números»: hallazgos con reglas fijas del servidor.
  final List<({String title, String detail})> findings;

  /// Tramo de la serie: `day`, `week` o `month`, según lo largo del periodo.
  final String granularity;

  /// Ingresos, gastos y ahorro por tramo (la hoja Evolución del Excel).
  final List<({String label, num income, num expense, num saving})> points;

  /// Si el Excel trae la hoja Presupuestos.
  final bool hasBudgets;

  /// Las primeras filas del CSV, tal como quedan en el archivo.
  final List<String> csvColumns;
  final List<List<String>> csvRows;
  final String csvText;
}

/// Saca el nombre de `Content-Disposition: attachment; filename="rinde_2026-10.csv"` (filenameFrom
/// de la web), o [fallback] si no llega. Sin barras: el nombre no puede salirse de la carpeta temporal.
String filenameFrom(String? header, String fallback) =>
    (RegExp(r'filename="?([^";]+)"?', caseSensitive: false).firstMatch(header ?? '')?.group(1) ?? fallback)
        .replaceAll(RegExp(r'[\\/]'), '_');

/// Exportar movimientos (reportService.js de la web, FT-0012). Vista previa y archivo los arma el
/// servidor con el mismo modelo: la app no genera archivos.
///
/// MODO DEMOSTRACIÓN: no hay repositorio demo. Los reportes los arma el servidor; una sesión demo no
/// saca peticiones del dispositivo (ApiClient responde demoNoBackend).
class ExportRepository {
  ExportRepository(this._api);
  final ApiClient _api;

  /// GET /reports/preview?from&to. 422 `NO_DATA` si el periodo no tiene movimientos.
  Future<ReportPreviewData> preview(String from, String to) async =>
      ReportPreviewData.fromJson(await _api.get('/reports/preview', query: {'from': from, 'to': to}));

  /// GET /reports/export?format&from&to[&detail=false]. 422 `NO_DATA` como arriba.
  Future<({Uint8List bytes, String filename})> export(
    ExportFormat format,
    String from,
    String to, {
    bool detail = true,
  }) async {
    final file = await _api.download(
      '/reports/export',
      query: {'format': format.name, 'from': from, 'to': to, if (!detail) 'detail': 'false'},
    );
    return (bytes: file.bytes, filename: filenameFrom(file.disposition, 'rinde_${from}_$to.${format.name}'));
  }
}

final exportRepositoryProvider = Provider<ExportRepository>(
  (ref) => ExportRepository(ref.watch(apiClientProvider)),
);
