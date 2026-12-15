import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/confirm_inline.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_art.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_segmented.dart';
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../../design/widgets/rinde_text_field.dart';
import '../../../auth/application/session_controller.dart';
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../../movements/application/movements_controller.dart' show movementCategoriesProvider;
import '../../../movements/domain/movement.dart' show CategoryOption;
import '../../application/account_writer.dart';
import 'account_sheet.dart';
import '../../../movements/presentation/widgets/category_icon.dart';
import '../../data/account_repository.dart' show newCategoryColor, newCategoryIcon;

/// Categorías propias que puede tener cada usuario (MAX_OWN de la web, igual que en la API).
const maxOwnCategories = 20;

/// Largo máximo del nombre (NAME_MAX de NewCategoryDialog.jsx).
const maxCategoryName = 30;

/// Una categoría propia con su tipo (`gasto` o `ingreso`, como la API).
typedef _Own = ({CategoryOption category, String type});

/// fallbackName de la web: adónde pasan los movimientos de una categoría borrada.
String _fallback(Tr t, String type) => type == 'ingreso' ? t('Otros ingresos') : t('Otros');

/// CustomCategories.jsx: las categorías propias, con su ícono y color, para crear, cambiar y eliminar.
/// Las 15 de todos no aparecen porque no se pueden cambiar.
class CategoriesSheet extends ConsumerStatefulWidget {
  const CategoriesSheet({super.key});

  @override
  ConsumerState<CategoriesSheet> createState() => _CategoriesSheetState();
}

class _CategoriesSheetState extends ConsumerState<CategoriesSheet> {
  String? _status;
  bool _showBase = false;

  /// null: la lista. Con valor: el formulario, para crear (category null) o renombrar.
  ({CategoryOption? category, String type})? _form;

  Future<void> _delete(_Own own) async {
    final t = ref.read(trProvider);
    final moved = await ref.read(accountWriterProvider).deleteCategory(own.category.key);
    if (!mounted) return;
    setState(
      () => _status = moved == 0
          ? t('Categoría eliminada.')
          : t('Categoría eliminada. {moved} {v2} a {type}.', {
              'moved': moved,
              // TEXTO NUEVO (la web deja el plural sin traducir).
              'v2': moved == 1 ? t('movimiento pasó') : t('movimientos pasaron'),
              'type': _fallback(t, own.type),
            }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final lists = ref.watch(movementCategoriesProvider(ref.watch(accountProvider)));
    final own = lists.value == null
        ? null
        : <_Own>[
            for (final c in lists.value!.expense)
              if (c.custom) (category: c, type: 'gasto'),
            for (final c in lists.value!.income)
              if (c.custom) (category: c, type: 'ingreso'),
          ];
    final count = own?.length ?? 0;

    if (_form case final form?) {
      return CategoryForm(
        category: form.category,
        initialType: form.type,
        onDone: (status) => setState(() {
          _form = null;
          _status = status;
        }),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetNote(
          '${t('Además de las 15 de siempre, puedes crear hasta')} $maxOwnCategories ${t('propias.')}'
          '${own == null ? '' : t(' Tienes {count} de {MAX_OWN}.', {'count': count, 'MAX_OWN': maxOwnCategories})}',
        ),
        const SizedBox(height: RindeSpace.s3),
        RindeButton(
          label: t('Nueva categoría'),
          variant: RindeButtonVariant.soft,
          leading: RindeIcon(RindeIcons.plus, size: 18, color: p.brand),
          onPressed: own == null || count >= maxOwnCategories
              ? null
              : () => setState(() {
                  _status = null;
                  _form = (category: null, type: 'gasto');
                }),
        ),
        if (_status case final status?) ...[
          const SizedBox(height: RindeSpace.s3),
          RindeBanner(message: status, tone: RindeBannerTone.success),
        ],
        const SizedBox(height: RindeSpace.s4),
        if (lists.hasError && !lists.isLoading)
          RindeBanner(
            message: moneyErrorText(lists.error!, t),
            action: RindeTextLink(
              label: t('Reintentar'),
              onPressed: () => ref.invalidate(movementCategoriesProvider),
            ),
          )
        else if (own == null)
          Row(
            children: [
              const RindeSpinner(size: 16),
              const SizedBox(width: RindeSpace.s2),
              Flexible(child: SheetNote(t('Cargando tus categorías…'))),
            ],
          )
        else if (own.isEmpty)
          // TEXTO NUEVO: la web también invita al botón «Nueva» de movimientos y presupuestos, que la app
          // aún no tiene.
          SheetNote(t('Aún no tienes categorías propias. Créalas aquí.'), tone: p.ink.withValues(alpha: 0.7))
        else
          for (var i = 0; i < own.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
            // La llave ata la pregunta de eliminar a su categoría: si otra se borra antes, no pasa a la
            // fila de al lado (y «Sí, eliminar» no borra la equivocada).
            _CategoryRow(
              key: ValueKey(own[i].category.key),
              own: own[i],
              onEdit: () => setState(() {
                _status = null;
                _form = (category: own[i].category, type: own[i].type);
              }),
              onDelete: () => _delete(own[i]),
            ),
          ],
        if (lists.value case final all?) ...[
          const SizedBox(height: RindeSpace.s3),
          RindeButton(
            label: _showBase ? t('Ocultar categorías incluidas') : t('Ver categorías incluidas'),
            variant: RindeButtonVariant.ghost,
            onPressed: () => setState(() => _showBase = !_showBase),
          ),
          if (_showBase)
            for (final (name, list) in [(t('Gasto'), all.expense), (t('Ingreso'), all.income)]) ...[
              const SizedBox(height: RindeSpace.s3),
              SheetNote(name),
              Wrap(
                spacing: RindeSpace.s3,
                runSpacing: RindeSpace.s2,
                children: [
                  for (final c in list)
                    if (!c.custom)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CategoryIcon(category: c.key, size: 28),
                          const SizedBox(width: RindeSpace.s2),
                          Text(c.name, style: RindeType.small.copyWith(color: p.ink)),
                        ],
                      ),
                ],
              ),
            ],
        ],
      ],
    );
  }
}

/// Una categoría propia con el lápiz y la papelera a la derecha (CustomCategories.jsx); la pregunta de
/// eliminar sale debajo.
class _CategoryRow extends ConsumerStatefulWidget {
  const _CategoryRow({super.key, required this.own, required this.onEdit, required this.onDelete});
  final _Own own;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  @override
  ConsumerState<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends ConsumerState<_CategoryRow> {
  bool _asking = false;

  @override
  Widget build(BuildContext context) {
    final own = widget.own;
    final t = ref.watch(trProvider);
    final p = context.palette;
    final name = own.category.name;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: RindeSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryIcon(category: own.category.key),
              const SizedBox(width: RindeSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RindeType.bodyMedium.copyWith(color: p.ink),
                    ),
                    SheetNote(own.type == 'gasto' ? t('Gasto') : t('Ingreso')),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onEdit,
                tooltip: t('Editar {name}', {'name': name}),
                style: IconButton.styleFrom(
                  minimumSize: const Size(RindeSize.tapTarget, RindeSize.tapTarget),
                ),
                icon: RindeIcon(RindeIcons.pencil, size: 18, color: p.inkMuted),
              ),
              IconButton(
                onPressed: _asking ? null : () => setState(() => _asking = true),
                tooltip: t('Eliminar {name}', {'name': name}),
                style: IconButton.styleFrom(
                  minimumSize: const Size(RindeSize.tapTarget, RindeSize.tapTarget),
                ),
                icon: RindeIcon(RindeIcons.trash2, size: 18, color: p.inkMuted),
              ),
            ],
          ),
          if (_asking)
            ConfirmInline(
              startConfirming: true,
              onCancel: () => setState(() => _asking = false),
              compact: true,
              label: t('Eliminar {name}', {'name': name}),
              question:
                  '${t('¿Eliminar “')}$name”? ${t('Sus movimientos pasarán a')} ${_fallback(t, own.type)} '
                  '${t('y sus presupuestos se borrarán.')}',
              confirmLabel: t('Sí, eliminar'),
              cancelLabel: t('No'),
              onConfirm: widget.onDelete,
              errorText: (e) => moneyErrorText(e, t),
            ),
        ],
      ),
    );
  }
}

/// «+ Nueva» de Anotar (NewCategoryDialog.jsx): crea una categoría del tipo del formulario y devuelve
/// su clave para dejarla elegida; null si se canceló.
Future<String?> showNewCategorySheet(BuildContext context, {required String type}) {
  final t = ProviderScope.containerOf(context, listen: false).read(trProvider);
  return showAccountSheet<String>(
    context,
    title: t('Nueva categoría de {typeLabel}', {'typeLabel': type}),
    child: Builder(
      builder: (context) {
        String? created;
        return CategoryForm(
          category: null,
          initialType: type,
          lockType: true,
          onCreated: (key) => created = key,
          onDone: (_) => Navigator.of(context).pop(created),
        );
      },
    ),
  );
}

/// NewCategoryDialogPanel.jsx: tipo (solo al crear), vista previa, nombre, ícono y color.
class CategoryForm extends ConsumerStatefulWidget {
  const CategoryForm({
    super.key,
    required this.category,
    required this.initialType,
    required this.onDone,
    this.lockType = false,
    this.onCreated,
  });
  final CategoryOption? category;
  final String initialType;

  /// true: el tipo viene del formulario que la pide (Anotar) y no se cambia aquí.
  final bool lockType;

  /// La clave de la recién creada.
  final ValueChanged<String>? onCreated;

  /// Con el aviso para la lista; null si se canceló.
  final ValueChanged<String?> onDone;

  @override
  ConsumerState<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends ConsumerState<CategoryForm> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late String _type = widget.initialType;
  late String _icon = kCategoryIcons.containsKey(widget.category?.icon)
      ? widget.category!.icon!
      : newCategoryIcon;
  late String _color = kCategoryColors.containsKey(widget.category?.color)
      ? widget.category!.color!
      : newCategoryColor;
  bool _saving = false;
  String? _error;

  // Al editar, el ícono guardado ya es una elección; al crear lo es desde que se toca uno.
  late bool _iconChosen = widget.category != null;

  bool get _editing => widget.category != null;

  /// Mientras no se haya elegido a mano, el ícono sigue al nombre: el suyo si el servidor lo tiene, o
  /// [kNamedArtIcon] para que el dibujo salga del nombre.
  void _followName() {
    _error = null;
    if (_iconChosen) return;
    final art = suggestCategoryArt(_name.text);
    if (art == null) {
      _icon = newCategoryIcon;
      return;
    }
    _icon = kCategoryArt.entries.where((e) => e.value == art).firstOrNull?.key ?? kNamedArtIcon;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = ref.read(trProvider);
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      setState(() => _error = t('Escribe un nombre para la categoría.'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final writer = ref.read(accountWriterProvider);
    try {
      if (widget.category case final category?) {
        await writer.updateCategory(category.key, name: name, icon: _icon, color: _color);
      } else {
        final key = await writer.createCategory(name: name, type: _type, icon: _icon, color: _color);
        widget.onCreated?.call(key);
      }
      if (mounted) widget.onDone(_editing ? t('Cambios guardados.') : t('Categoría creada.'));
    } on Object catch (e) {
      if (mounted) setState(() => _error = moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final cancel = RindeButton(
      label: t('Cancelar'),
      variant: RindeButtonVariant.outline,
      onPressed: _saving ? null : () => widget.onDone(null),
    );
    final save = RindeButton(
      label: _editing ? t('Guardar') : t('Crear'),
      loading: _saving,
      onPressed: _submit,
    );
    return PopScope(
      canPop: !_saving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Desde Anotar el título ya lo pone la hoja.
          if (!widget.lockType)
            Text(
              _editing ? t('Editar categoría') : t('Nueva categoría de {typeLabel}', {'typeLabel': _type}),
              style: RindeType.bodyMedium.copyWith(color: p.ink),
            ),
          if (!_editing && !widget.lockType) ...[
            const SizedBox(height: RindeSpace.s4),
            RindeSegmented<String>(
              semanticLabel: t('Tipo'),
              options: {'gasto': t('Gasto'), 'ingreso': t('Ingreso')},
              value: _type,
              onChanged: _saving ? null : (type) => setState(() => _type = type),
            ),
          ],
          const SizedBox(height: RindeSpace.s4),
          _Preview(name: _name.text.trim(), icon: _icon, color: _color),
          const SizedBox(height: RindeSpace.s4),
          RindeTextField(
            label: t('Nombre'),
            hint: _type == 'gasto' ? t('Mascotas, Gimnasio, Universidad…') : t('Ventas, Arriendo recibido…'),
            controller: _name,
            maxLength: maxCategoryName,
            autofocus: true,
            enabled: !_saving,
            textCapitalization: TextCapitalization.sentences,
            serverError: _error,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            // También redibuja la vista previa con el nombre.
            onChanged: (_) => setState(_followName),
          ),
          if (!_iconChosen)
            if (suggestCategoryArt(_name.text) case final art?) ...[
              const SizedBox(height: RindeSpace.s2),
              Row(
                spacing: RindeSpace.s2,
                children: [
                  RindeIcon(RindeIcons.sparkles, size: 16, color: p.brand),
                  Expanded(
                    child: Text(
                      t('Rinde sugiere «{name}». Puedes cambiarlo.', {'name': t(kArtLabels[art]!)}),
                      style: RindeType.meta.copyWith(color: p.brand),
                    ),
                  ),
                ],
              ),
            ],
          const SizedBox(height: RindeSpace.s5),
          _IconChoice(
            value: _icon,
            name: _name.text,
            onChanged: _saving
                ? null
                : (icon) => setState(() {
                    _icon = icon;
                    _iconChosen = true;
                  }),
          ),
          const SizedBox(height: RindeSpace.s5),
          _ColorChoice(value: _color, onChanged: _saving ? null : (color) => setState(() => _color = color)),
          const SizedBox(height: RindeSpace.s6),
          // Mitad y mitad como la web; si una etiqueta no cabe en una línea, uno debajo del otro.
          RindeButtonRow(primary: save, secondary: cancel, leading: true, even: true),
          if (!_editing) ...[
            const SizedBox(height: RindeSpace.s3),
            Text(
              t('Puedes tener hasta 20 categorías propias.'),
              textAlign: TextAlign.center,
              style: RindeType.caption.copyWith(color: p.inkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nombre de cada ícono que se puede elegir, para el lector y la etiqueta (ICON_OPTIONS de la web).
const _iconLabels = {
  'paw-print': 'Mascota',
  'dumbbell': 'Gimnasio',
  'gift': 'Regalo',
  'plane': 'Viaje',
  'baby': 'Bebé',
  'car': 'Carro',
  'fuel': 'Gasolina',
  'coffee': 'Café',
  'pizza': 'Comida',
  'beer': 'Salidas',
  'gamepad': 'Juegos',
  'music': 'Música',
  'book': 'Libros',
  'shopping-cart': 'Compras',
  'heart': 'Pareja',
  'smartphone': 'Celular',
  'scissors': 'Belleza',
  'briefcase': 'Trabajo',
  'piggy-bank': 'Ahorro',
  'sparkles': 'Otro',
};

/// Nombre de cada color (COLOR_OPTIONS de la web).
const _colorLabels = {
  'orange': 'Naranja',
  'sky': 'Celeste',
  'amber': 'Ámbar',
  'rose': 'Rosado',
  'teal': 'Verde azulado',
  'fuchsia': 'Fucsia',
  'indigo': 'Índigo',
  'emerald': 'Esmeralda',
};

/// Cómo se verá la categoría: el ícono en su color y el nombre (o «Tu categoría»).
class _Preview extends ConsumerWidget {
  const _Preview({required this.name, required this.icon, required this.color});
  final String name;
  final String icon;
  final String color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s3),
      decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: RindeRadius.brX2),
      child: Row(
        children: [
          CategoryBadge(
            art: customCategoryArt(icon: icon, name: name),
            icon: kCategoryIcons[icon],
            colorKey: color,
            size: 56,
          ),
          const SizedBox(width: RindeSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('Así se verá'), style: RindeType.meta.copyWith(color: p.inkMuted)),
                Text(
                  name.isEmpty ? t('Tu categoría') : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// «Ícono»: los 20 en una cuadrícula que llena el ancho, con el elegido en violeta.
class _IconChoice extends ConsumerWidget {
  const _IconChoice({required this.value, required this.name, required this.onChanged});
  final String value;

  /// El nombre escrito: el cuadro «Otro» muestra el dibujo que sugiere.
  final String name;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('Ícono'), style: RindeType.label.copyWith(color: p.inkLabel)),
        const SizedBox(height: RindeSpace.s2),
        LayoutBuilder(
          builder: (context, constraints) {
            // grid-cols-[repeat(auto-fill,minmax(2.75rem,1fr))] con gap-2, pero de 48 y no de 44: el
            // mínimo que Android pide para tocar.
            const gap = RindeSpace.s2, min = RindeSize.tapTarget;
            final columns = ((constraints.maxWidth + gap) / (min + gap)).floor().clamp(1, 20);
            final side = (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final MapEntry(:key, value: icon) in kCategoryIcons.entries)
                  Semantics(
                    label: t(_iconLabels[key]!),
                    button: true,
                    selected: key == value,
                    inMutuallyExclusiveGroup: true,
                    // excludeSemantics quita también el toque del InkWell: va aquí para TalkBack.
                    onTap: onChanged == null ? null : () => onChanged!(key),
                    excludeSemantics: true,
                    child: Tooltip(
                      message: t(_iconLabels[key]!),
                      child: Material(
                        color: key == value ? p.brandSoft.withValues(alpha: 0.6) : Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: RindeRadius.brXl,
                          side: BorderSide(
                            color: key == value ? p.brand : p.line,
                            width: key == value ? 2 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onChanged == null ? null : () => onChanged!(key),
                          child: SizedBox(
                            width: side,
                            height: RindeSize.tapTarget,
                            child: Center(
                              child: switch (iconChoiceArt(key, name)) {
                                final art? => RindeArtImage(art, size: 32),
                                null => RindeIcon(
                                  icon,
                                  size: 20,
                                  color: key == value ? p.brand : p.ink.withValues(alpha: 0.7),
                                ),
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// «Color»: las 8 muestras redondas; la elegida con un aro.
class _ColorChoice extends ConsumerWidget {
  const _ColorChoice({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('Color'), style: RindeType.label.copyWith(color: p.inkLabel)),
        const SizedBox(height: RindeSpace.s2),
        // Los 8 en un renglón: cada uno toma un octavo del ancho (44 px como máximo, 36 como mínimo) y
        // 48 de alto, el mínimo que Android pide para tocar.
        LayoutBuilder(
          builder: (context, constraints) {
            final side = (constraints.maxWidth / 8).floorToDouble().clamp(36.0, 44.0);
            return Wrap(
              runSpacing: RindeSpace.s1,
              children: [
                for (final MapEntry(:key, value: color) in kCategoryColors.entries)
                  Semantics(
                    label: t(_colorLabels[key]!),
                    button: true,
                    selected: key == value,
                    inMutuallyExclusiveGroup: true,
                    onTap: onChanged == null ? null : () => onChanged!(key),
                    excludeSemantics: true,
                    child: Tooltip(
                      message: t(_colorLabels[key]!),
                      child: InkResponse(
                        onTap: onChanged == null ? null : () => onChanged!(key),
                        radius: side / 2,
                        child: SizedBox(
                          width: side,
                          height: RindeSize.tapTarget,
                          child: Center(
                            child: Container(
                              width: side - 6,
                              height: side - 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: key == value
                                    ? Border.all(color: p.ink.withValues(alpha: 0.7), width: 2)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: side - 16,
                                height: side - 16,
                                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
