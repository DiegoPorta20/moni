import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../transactions/domain/models.dart';
import '../transactions/providers.dart';
import '../transactions/ui/widgets.dart';
import 'dialogs.dart';

/// Hoja inferior para crear o editar una categoría.
Future<void> showCategoryEditor(
  BuildContext context, {
  required TxType type,
  Category? existing,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CategoryEditor(type: type, existing: existing),
    );

class _CategoryEditor extends ConsumerStatefulWidget {
  const _CategoryEditor({required this.type, this.existing});

  final TxType type;
  final Category? existing;

  @override
  ConsumerState<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<_CategoryEditor> {
  late final TextEditingController _name;
  late String _icon;
  late int _color;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _name = TextEditingController(text: c?.name ?? '');
    _icon = c?.icon ?? 'label';
    _color = c?.color ?? categoryColors.first;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    final repo = ref.read(transactionsRepositoryProvider);
    try {
      final c = widget.existing;
      if (c == null) {
        await repo.createCategory(name: name, type: widget.type, icon: _icon, color: _color);
      } else {
        await repo.updateCategory(c.id, name: name, icon: _icon, color: _color);
      }
      ref.invalidate(categoriesProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e);
    }
  }

  Future<void> _delete() async {
    final c = widget.existing!;
    final ok = await confirmDelete(
      context,
      '¿Eliminar «${c.name}»?',
      'Sus movimientos quedarán sin categoría y se borrarán sus reglas.',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(transactionsRepositoryProvider).deleteCategory(c.id);
      ref
        ..invalidate(categoriesProvider)
        ..invalidate(rulesProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = Category(
      id: '',
      name: _name.text,
      type: widget.type,
      icon: _icon,
      color: _color,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryAvatar(category: preview, size: 52),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: widget.existing == null,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: widget.type == TxType.expense
                          ? 'Categoría de gasto'
                          : 'Categoría de ingreso',
                      counterText: '',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Color', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final color in categoryColors)
                  _ColorDot(
                    color: Color(color),
                    selected: color == _color,
                    onTap: () => setState(() => _color = color),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Ícono', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in categoryIcons.entries)
                  IconButton(
                    isSelected: entry.key == _icon,
                    style: IconButton.styleFrom(
                      backgroundColor: entry.key == _icon
                          ? Color(_color).withValues(alpha: 0.18)
                          : null,
                    ),
                    color: entry.key == _icon ? Color(_color) : null,
                    icon: Icon(entry.value),
                    onPressed: () => setState(() => _icon = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving || _name.text.trim().isEmpty ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Guardar'),
            ),
            if (widget.existing != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _saving ? null : _delete,
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Eliminar categoría'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3)
              : null,
        ),
        child: selected ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
      ),
    );
  }
}
