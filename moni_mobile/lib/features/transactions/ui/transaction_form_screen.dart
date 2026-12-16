import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/money.dart';
import '../../categories/dialogs.dart';
import '../domain/models.dart';
import '../providers.dart';
import 'widgets.dart';

/// Crear un movimiento manual, o editar/confirmar uno existente.
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key, this.existing});

  final MoneyTransaction? existing;

  @override
  ConsumerState<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _description;
  late final TextEditingController _counterparty;
  late TxType _type;
  late String _currency;
  late DateTime _occurredAt;
  String? _categoryId;
  bool _rememberCategory = false;
  bool _saving = false;

  MoneyTransaction? get _existing => widget.existing;

  @override
  void initState() {
    super.initState();
    final tx = _existing;
    _type = tx?.type ?? TxType.expense;
    _currency = tx?.currency ?? 'PEN';
    _occurredAt = tx?.occurredAt ?? DateTime.now();
    _categoryId = tx?.categoryId;
    _amount = TextEditingController(
      text: tx == null ? '' : (tx.amountCents / 100).toStringAsFixed(2),
    );
    _description = TextEditingController(text: tx?.description ?? '');
    _counterparty = TextEditingController(text: tx?.counterparty ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _counterparty.dispose();
    super.dispose();
  }

  /// Texto que se usará como patrón de la regla "recordar categoría".
  String get _rulePattern {
    final c = _counterparty.text.trim();
    return c.isNotEmpty ? c : _description.text.trim();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    setState(() {
      _occurredAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _occurredAt.hour,
        time?.minute ?? _occurredAt.minute,
      );
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = ref.read(transactionsRepositoryProvider);
    final draft = TransactionDraft(
      type: _type,
      amountCents: parseAmountToCents(_amount.text)!,
      currency: _currency,
      occurredAt: _occurredAt,
      description: _description.text,
      counterparty: _counterparty.text,
      categoryId: _categoryId,
    );
    try {
      final tx = _existing;
      if (tx == null) {
        await repo.create(draft);
      } else {
        await repo.update(tx.id, draft);
      }
      if (_rememberCategory && _categoryId != null && _rulePattern.length >= 2) {
        final ruleId = await repo.saveRule(_rulePattern, _categoryId!);
        ref.invalidate(rulesProvider);
        await _offerApplyRule(ruleId);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
    }
  }

  /// Tras crear una regla, ofrece aplicarla a los movimientos anteriores.
  Future<void> _offerApplyRule(String ruleId) async {
    final repo = ref.read(transactionsRepositoryProvider);
    final count = await repo.countRuleMatches(ruleId);
    if (count == 0 || !mounted) return;
    final apply = await confirmApplyRule(context, _rulePattern, count);
    if (apply) await repo.applyRule(ruleId);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar movimiento?'),
        content: const Text('Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(transactionsRepositoryProvider).delete(_existing!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tx = _existing;
    final categories = (ref.watch(categoriesProvider).value ?? const <Category>[])
        .where((c) => c.type == _type)
        .toList();
    // Llegó solo (por notificación de Interbank, o por correo antes), no a mano.
    final fromEmail = tx != null && tx.source != TxSource.manual;
    final fromNotification = tx?.source == TxSource.notification;

    return Scaffold(
      appBar: AppBar(
        title: Text(tx == null
            ? 'Nuevo movimiento'
            : tx.status == TxStatus.review
                ? 'Revisar movimiento'
                : 'Editar movimiento'),
        actions: [
          if (tx != null)
            IconButton(
              tooltip: 'Eliminar',
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (fromEmail && tx.rawSubject != null) ...[
              Card(
                child: ListTile(
                  leading: Icon(fromNotification
                      ? Icons.notifications_none
                      : Icons.mail_outline),
                  title: Text(fromNotification
                      ? 'Detectado por notificación'
                      : 'Detectado por correo'),
                  subtitle: Text(tx.rawSubject!),
                ),
              ),
              const SizedBox(height: 16),
            ],
            SegmentedButton<TxType>(
              segments: const [
                ButtonSegment(
                  value: TxType.expense,
                  label: Text('Gasto'),
                  icon: Icon(Icons.north_east),
                ),
                ButtonSegment(
                  value: TxType.income,
                  label: Text('Ingreso'),
                  icon: Icon(Icons.south_west),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() {
                _type = s.first;
                _categoryId = null;
              }),
            ),
            const SizedBox(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonHideUnderline(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12, right: 8),
                    child: DropdownButton<String>(
                      value: _currency,
                      style: theme.textTheme.headlineSmall,
                      items: [
                        for (final e in currencySymbols.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() => _currency = v!),
                    ),
                  ),
                ),
                Expanded(
                  child: TextFormField(
                    controller: _amount,
                    autofocus: tx == null,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(hintText: '0.00'),
                    validator: (v) => parseAmountToCents(v ?? '') == null
                        ? 'Ingresa un monto válido'
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Descripción',
                hintText: 'Ej. Almuerzo, pasaje, sueldo',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _counterparty,
              textCapitalization: TextCapitalization.words,
              maxLength: 120,
              decoration: InputDecoration(
                labelText: _type == TxType.expense ? 'Comercio o persona' : 'De quién',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(DateFormat("EEEE d 'de' MMMM, HH:mm", 'es').format(_occurredAt)),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _pickDateTime,
            ),
            const SizedBox(height: 12),
            Text('Categoría', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  ChoiceChip(
                    avatar: Icon(c.iconData, size: 18, color: c.colorValue),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (sel) => setState(() => _categoryId = sel ? c.id : null),
                  ),
              ],
            ),
            if (fromEmail) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _rememberCategory,
                onChanged: _categoryId == null
                    ? null
                    : (v) => setState(() => _rememberCategory = v ?? false),
                title: const Text('Usar siempre esta categoría'),
                subtitle: Text(_rulePattern.isEmpty
                    ? 'Escribe un comercio o descripción'
                    : 'Para movimientos que mencionen «$_rulePattern»'),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              child: _saving
                  ? const SizedBox.square(
                      dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(tx?.status == TxStatus.review ? 'Confirmar' : 'Guardar'),
            ),
            if (categories.isEmpty) ...[
              const SizedBox(height: 16),
              const EmptyState(
                icon: Icons.category_outlined,
                message: 'Cargando categorías…',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
