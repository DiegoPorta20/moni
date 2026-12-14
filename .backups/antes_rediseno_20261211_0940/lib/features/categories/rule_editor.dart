import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../transactions/domain/models.dart';
import '../transactions/providers.dart';
import 'dialogs.dart';

/// Hoja inferior para crear o editar una regla de categorización.
Future<void> showRuleEditor(BuildContext context, {CategoryRule? existing}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RuleEditor(existing: existing),
    );

class _RuleEditor extends ConsumerStatefulWidget {
  const _RuleEditor({this.existing});

  final CategoryRule? existing;

  @override
  ConsumerState<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends ConsumerState<_RuleEditor> {
  late final TextEditingController _pattern;
  String? _categoryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _pattern = TextEditingController(text: widget.existing?.pattern ?? '');
    _categoryId = widget.existing?.categoryId;
  }

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  bool get _valid => _pattern.text.trim().length >= 2 && _categoryId != null;

  Future<void> _save() async {
    setState(() => _saving = true);
    final repo = ref.read(transactionsRepositoryProvider);
    final pattern = _pattern.text.trim();
    try {
      final old = widget.existing;
      final ruleId = old == null
          ? await repo.saveRule(pattern, _categoryId!)
          : await repo.updateRule(old.id, pattern, _categoryId!);
      ref.invalidate(rulesProvider);

      final count = await repo.countRuleMatches(ruleId);
      if (count > 0 && mounted && await confirmApplyRule(context, pattern, count)) {
        await repo.applyRule(ruleId);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = ref.watch(categoriesProvider).value ?? const <Category>[];

    Widget group(String title, TxType type) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories.where((c) => c.type == type))
                  ChoiceChip(
                    avatar: Icon(c.iconData, size: 18, color: c.colorValue),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.existing == null ? 'Nueva regla' : 'Editar regla',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Los movimientos cuyo comercio o descripción contenga este texto '
              'tomarán la categoría elegida.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pattern,
              autofocus: widget.existing == null,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Si contiene…',
                hintText: 'Ej. NETFLIX, UBER, PLAZA VEA',
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            Text('Usar la categoría', style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            group('Gastos', TxType.expense),
            group('Ingresos', TxType.income),
            FilledButton(
              onPressed: _saving || !_valid ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: const Text('Guardar regla'),
            ),
          ],
        ),
      ),
    );
  }
}
