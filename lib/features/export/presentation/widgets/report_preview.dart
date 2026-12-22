import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_logo.dart';
import '../../../../design/widgets/rinde_segmented.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../data/export_repository.dart';

/// Vista previa del reporte antes de descargarlo (ReportPreview.jsx, FT-0012). Cada formato se ve como
/// lo que es: el Excel como un tablero con las hojas del libro, el PDF como su primera página y el CSV
/// como una tabla de datos. Todas las cifras vienen de GET /reports/preview, el mismo modelo que arma
/// los archivos. Ingresos en verde y gastos en violeta, como en los archivos; ningún dato depende solo
/// del color: cada barra lleva su nombre y su monto al lado.
class ReportPreview extends StatelessWidget {
  const ReportPreview({
    super.key,
    required this.data,
    required this.format,
    required this.periodTitle,
    required this.detail,
  });

  final ReportPreviewData data;
  final ExportFormat format;

  /// «Noviembre de 2026» o «3 nov 2026 – 20 nov 2026».
  final String periodTitle;

  /// Si el PDF llevará la tabla de movimientos.
  final bool detail;

  @override
  Widget build(BuildContext context) => switch (format) {
    ExportFormat.xlsx => _ExcelPreview(data: data, periodTitle: periodTitle),
    ExportFormat.pdf => _PdfPreview(data: data, periodTitle: periodTitle, detail: detail),
    ExportFormat.csv => _CsvPreview(data: data),
  };
}

/// El tramo de la serie, para «Ingresos y gastos por día».
String _granularity(String value, Tr t) => switch (value) {
  'week' => t('semana'),
  'month' => t('mes'),
  _ => t('día'),
};

class _BlockTitle extends StatelessWidget {
  const _BlockTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RindeSpace.s2),
    child: Semantics(
      header: true,
      child: Text(text, style: RindeType.caption.w(FontWeight.w600).copyWith(color: context.palette.brand)),
    ),
  );
}

/// El marco de una hoja: borde, cabecera con la marca y, si hay, un pie.
class _Page extends StatelessWidget {
  const _Page({required this.header, required this.children, this.footer});

  final Widget header;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: RindeRadius.brXl,
        border: Border.all(color: p.line),
      ),
      child: ClipRRect(
        borderRadius: RindeRadius.brXl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.canvas,
                border: Border(bottom: BorderSide(color: p.brand, width: 2)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
                child: header,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(RindeSpace.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: RindeSpace.s4,
                children: children,
              ),
            ),
            ?footer,
          ],
        ),
      ),
    );
  }
}

/// Los cuatro indicadores del periodo, dos por fila; cada celda crece con su texto.
class _Kpis extends ConsumerWidget {
  const _Kpis(this.data);
  final ReportPreviewData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final money = moneyOf(ref);
    final kpis = [
      (t('Ingresos'), money(data.income), p.positive.withValues(alpha: 0.1), p.positive),
      (t('Gastos'), money(data.expense), p.brandSoft, p.brand),
      if (data.saving > 0) (t('Ahorro'), money(data.saving), p.surfaceMuted, p.ink),
      (t('Balance neto'), money(data.balance), p.surfaceMuted, data.balance < 0 ? p.negative : p.ink),
      (t('Movimientos'), '${data.count}', p.surfaceMuted, p.ink),
    ];
    return Wrap(
      runSpacing: RindeSpace.s2,
      children: [
        for (final (i, (label, value, background, color)) in kpis.indexed)
          FractionallySizedBox(
            widthFactor: 0.5,
            child: Padding(
              // 8 entre las dos columnas.
              padding: EdgeInsetsDirectional.only(
                end: i.isEven ? RindeSpace.s1 : 0,
                start: i.isOdd ? RindeSpace.s1 : 0,
              ),
              child: MergeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(RindeRadius.sm),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: RindeType.caption.copyWith(color: p.inkMuted)),
                        MoneyText(
                          value,
                          money: money,
                          fit: true,
                          style: RindeType.control.w(FontWeight.w600).copyWith(color: color),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Gastos por categoría en barras (las cinco mayores), con nombre y monto a la vista.
class _CategoryBars extends ConsumerWidget {
  const _CategoryBars(this.data);
  final ReportPreviewData data;

  static const _max = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final money = moneyOf(ref);
    final shown = data.categories.take(_max).toList();
    if (shown.isEmpty) {
      return Text(t('Sin gastos en el periodo.'), style: RindeType.caption.copyWith(color: p.inkMuted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RindeType.caption.copyWith(color: p.ink),
                    ),
                  ),
                  const SizedBox(width: RindeSpace.s2),
                  Expanded(
                    flex: 4,
                    child: ExcludeSemantics(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: SizedBox(
                          height: 8,
                          child: ColoredBox(
                            color: p.surfaceMuted,
                            child: FractionallySizedBox(
                              alignment: AlignmentDirectional.centerStart,
                              widthFactor: shown.first.amount > 0
                                  ? (c.amount / shown.first.amount).clamp(0.02, 1).toDouble()
                                  : 0.02,
                              child: ColoredBox(color: p.brand),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: RindeSpace.s2),
                  MoneyText(
                    money(c.amount),
                    money: money,
                    style: RindeType.caption.copyWith(color: p.inkMuted),
                  ),
                ],
              ),
            ),
          ),
        if (data.categories.length > _max)
          Text(
            '${t('y')} ${data.categories.length - _max} ${t('más en el archivo')}',
            style: RindeType.caption.copyWith(color: p.inkMuted),
          ),
      ],
    );
  }
}

/// Ingresos y gastos por tramo en columnas pequeñas: un resumen visual (los montos exactos van en la
/// hoja Evolución); el lector oye el tramo y el primer y el último día.
class _SeriesColumns extends ConsumerWidget {
  const _SeriesColumns(this.data);
  final ReportPreviewData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final points = data.points;
    final small = RindeType.caption.copyWith(color: p.inkMuted, fontSize: 11);
    if (points.isEmpty) return Text(t('El periodo todavía no empieza.'), style: small);
    final hasSaving = data.saving > 0;
    final top = points.fold<num>(1, (m, e) => math.max(m, math.max(e.income, math.max(e.expense, e.saving))));
    double share(num value) => value > 0 ? math.max(0.03, value / top).toDouble() : 0;
    Widget bar(num value, Color color) => Flexible(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 8),
        child: FractionallySizedBox(
          heightFactor: share(value),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(1)),
            ),
          ),
        ),
      ),
    );
    Widget legend(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: RindeSpace.s1,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        Text(text, style: small),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          image: true,
          label: t('Ingresos y gastos por {v1}, del {label} al {label2}', {
            'v1': _granularity(data.granularity, t),
            'label': points.first.label,
            'label2': points.last.label,
          }),
          excludeSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.line)),
            ),
            child: SizedBox(
              height: 64,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 1,
                children: [
                  for (final point in points)
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 1,
                        children: [
                          bar(point.income, p.positive),
                          bar(point.expense, p.brand),
                          if (hasSaving) bar(point.saving, p.ink),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: RindeSpace.s1),
        ExcludeSemantics(
          child: Row(
            children: [
              Text(points.first.label, style: small),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: RindeSpace.s3,
                  children: [
                    legend(p.positive, t('Ingresos')),
                    legend(p.brand, t('Gastos')),
                    if (hasSaving) legend(p.ink, t('Ahorro')),
                  ],
                ),
              ),
              Text(points.last.label, style: small),
            ],
          ),
        ),
      ],
    );
  }
}

/// Excel: el tablero de la hoja Resumen, con las pestañas del libro abajo.
class _ExcelPreview extends ConsumerWidget {
  const _ExcelPreview({required this.data, required this.periodTitle});
  final ReportPreviewData data;
  final String periodTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final sheets = [
      t('Resumen'),
      t('Movimientos'),
      t('Categorías'),
      t('Evolución'),
      if (data.hasBudgets) t('Presupuestos'),
    ];
    return _Page(
      header: Row(
        children: [
          const RindeLogoMark(size: 24),
          const SizedBox(width: RindeSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  t('Reporte financiero'),
                  style: RindeType.caption.w(FontWeight.w600).copyWith(color: p.ink),
                ),
                Text(
                  periodTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RindeType.caption.copyWith(color: p.inkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
      footer: Semantics(
        container: true,
        label: t('Hojas del libro'),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: p.surfaceMuted,
            border: Border(top: BorderSide(color: p.line)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(RindeSpace.s2, 6, RindeSpace.s2, 0),
            child: Row(
              spacing: RindeSpace.s1,
              children: [
                for (final (i, sheet) in sheets.indexed)
                  Semantics(
                    selected: i == 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: i == 0 ? p.surface : null,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(RindeRadius.sm)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Text(
                          sheet,
                          style: i == 0
                              ? RindeType.caption.w(FontWeight.w600).copyWith(color: p.brand)
                              : RindeType.caption.copyWith(color: p.inkMuted),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      children: [
        _Kpis(data),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_BlockTitle(t('Gastos por categoría')), _CategoryBars(data)],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BlockTitle('${t('Ingresos y gastos por')} ${_granularity(data.granularity, t)}'),
            _SeriesColumns(data),
          ],
        ),
      ],
    );
  }
}

/// PDF: la primera página del reporte, en miniatura.
class _PdfPreview extends ConsumerWidget {
  const _PdfPreview({required this.data, required this.periodTitle, required this.detail});
  final ReportPreviewData data;
  final String periodTitle;
  final bool detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return _Page(
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const RindeLogoMark(size: 24),
              const Spacer(),
              Text(
                t('REPORTE FINANCIERO'),
                style: RindeType.caption
                    .w(FontWeight.w600)
                    .copyWith(color: p.inkMuted, fontSize: 10, letterSpacing: 0.6),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s2),
          Text(
            t('Tu dinero, en perspectiva'),
            style: RindeType.title.w(FontWeight.w600).copyWith(color: p.ink),
          ),
          Text(periodTitle, style: RindeType.caption.w(FontWeight.w600).copyWith(color: p.brand)),
        ],
      ),
      footer: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
          child: Text(
            detail
                // TEXTO NUEVO: la web deja «tu movimiento» y «tus N movimientos» sin traducir.
                ? t('Después: movimiento del dinero, gastos destacados y el detalle de {v1}.', {
                    'v1': data.count == 1
                        ? t('tu movimiento')
                        : t('tus {count} movimientos', {'count': data.count}),
                  })
                : t('Después: movimiento del dinero y gastos destacados. Sin el detalle de movimientos.'),
            style: RindeType.caption.copyWith(color: p.inkMuted),
          ),
        ),
      ),
      children: [
        _Kpis(data),
        if (data.findings.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RindeSpace.s2,
            children: [
              _BlockTitle(t('Lo que dicen tus números')),
              for (final f in data.findings)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: p.surfaceMuted,
                    borderRadius: BorderRadius.circular(RindeRadius.sm),
                    border: Border(left: BorderSide(color: p.brand, width: 2)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.title, style: RindeType.caption.w(FontWeight.w600).copyWith(color: p.ink)),
                          // El detalle trae montos escritos por el servidor: con los montos ocultos no va.
                          if (!moneyOf(ref).hidden) ...[
                            const SizedBox(height: 2),
                            Text(f.detail, style: RindeType.caption.copyWith(color: p.inkMuted)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_BlockTitle(t('Gastos por categoría')), _CategoryBars(data)],
        ),
      ],
    );
  }
}

/// CSV: las primeras filas, como tabla o como el texto que queda en el archivo.
class _CsvPreview extends ConsumerStatefulWidget {
  const _CsvPreview({required this.data});
  final ReportPreviewData data;

  @override
  ConsumerState<_CsvPreview> createState() => _CsvPreviewState();
}

class _CsvPreviewState extends ConsumerState<_CsvPreview> {
  var _table = true;

  /// La columna del monto (fecha, tipo, categoría, descripción, monto, origen) va a la derecha.
  static const _amountColumn = 4;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final data = widget.data;
    final cell = RindeType.caption.copyWith(color: p.ink);
    final money = moneyOf(ref);
    final frame = BoxDecoration(
      borderRadius: RindeRadius.brXl,
      border: Border.all(color: p.line),
    );
    // TEXTO NUEVO: la web deja «registro», «registros» y «columnas» sin traducir.
    final stats = [
      ('${data.count}', data.count == 1 ? t('registro') : t('registros')),
      ('${data.csvColumns.length}', t('columnas')),
      ('UTF-8', t('separado por ;')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RindeSpace.s3,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RindeSpace.s2,
            children: [
              for (final (value, label) in stats)
                Expanded(
                  child: MergeSemantics(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.surfaceMuted,
                        borderRadius: BorderRadius.circular(RindeRadius.sm),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: RindeSpace.s2,
                          vertical: RindeSpace.s2,
                        ),
                        child: Column(
                          children: [
                            Text(
                              value,
                              style: RindeType.control.w(FontWeight.w600).tabular.copyWith(color: p.ink),
                            ),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: RindeType.caption.copyWith(color: p.inkMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        RindeSegmented<bool>(
          semanticLabel: t('Cómo ver los datos'),
          options: {true: t('Tabla'), false: t('Texto')},
          value: _table,
          onChanged: (table) => setState(() => _table = table),
        ),
        if (_table)
          Semantics(
            container: true,
            label: t('Primeras filas del archivo'),
            child: DecoratedBox(
              decoration: frame,
              child: ClipRRect(
                borderRadius: RindeRadius.brXl,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Table(
                    defaultColumnWidth: const IntrinsicColumnWidth(),
                    children: [
                      TableRow(
                        decoration: BoxDecoration(color: p.surfaceMuted),
                        children: [
                          for (final (j, column) in data.csvColumns.indexed)
                            _CsvCell(
                              column,
                              right: j == _amountColumn,
                              style: RindeType.caption.w(FontWeight.w600).copyWith(color: p.inkMuted),
                            ),
                        ],
                      ),
                      for (final row in data.csvRows)
                        TableRow(
                          decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: p.line)),
                          ),
                          children: [
                            for (var j = 0; j < data.csvColumns.length; j++)
                              _CsvCell(
                                j == _amountColumn && money.hidden
                                    ? money.mask
                                    : (j < row.length ? row[j] : ''),
                                right: j == _amountColumn,
                                style: j == _amountColumn ? cell.tabular : cell,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else
          Semantics(
            container: true,
            label: t('Primeras líneas del archivo'),
            child: DecoratedBox(
              decoration: frame.copyWith(color: p.surfaceMuted),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(RindeSpace.s3),
                child: Text(
                  // Con los montos ocultos, el texto del archivo no se muestra (lleva cada monto).
                  money.hidden
                      ? t('Con los montos ocultos, el texto del archivo no se muestra.')
                      : data.csvText,
                  style: cell.copyWith(
                    fontFamily: 'monospace',
                    fontFamilyFallback: const ['Menlo', 'Courier'],
                    height: 1.6,
                  ),
                ),
              ),
            ),
          ),
        Text(
          '${data.count > data.csvRows.length ? t('Se muestran {length} de {count} filas. ', {'length': data.csvRows.length, 'count': data.count}) : ''}'
          '${t('Fechas AAAA-MM-DD y montos sin símbolos: se abre en Excel, Google Sheets y Numbers, o se importa en otra herramienta.')}',
          style: RindeType.caption.copyWith(color: p.inkMuted),
        ),
      ],
    );
  }
}

/// Una celda de la tabla del CSV: una sola línea de hasta 160 de ancho.
class _CsvCell extends StatelessWidget {
  const _CsvCell(this.text, {required this.style, this.right = false});
  final String text;
  final TextStyle style;
  final bool right;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: RindeSpace.s2),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 160),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: right ? TextAlign.right : TextAlign.left,
        style: style,
      ),
    ),
  );
}
