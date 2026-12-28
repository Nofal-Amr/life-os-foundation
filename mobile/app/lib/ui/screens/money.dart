import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/dates.dart';
import '../../logic/money.dart';
import '../theme.dart';
import '../widgets.dart';

/// Money until payday: what's left, how that was worked out, and what moved.
class MoneyScreen extends StatelessWidget {
  const MoneyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final accounts = app.accounts;
    final left = app.leftToSpend;
    final transactions = app.store.all('transactions').toList()
      ..sort((a, b) {
        final byDay = '${b['date']}'.compareTo('${a['date']}');
        return byDay != 0 ? byDay : '${b['created_at']}'.compareTo('${a['created_at']}');
      });
    final shown = transactions.take(80).toList();
    final month = spentDuring(transactions, app.today.substring(0, 7));

    return Scaffold(
      appBar: AppBar(title: Text(t('Money', 'الفلوس'))),
      floatingActionButton: accounts.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => openSheet<void>(context, const TransactionForm()),
              icon: const Icon(Icons.add_rounded),
              label: Text(t('Add', 'ضيف')),
            ),
      body: accounts.isEmpty
          ? Nothing(
              t('Where is your money?', 'فلوسك فين؟'),
              detail: t(
                'Add your wallet or bank with what is in it now. Everything after that is counted from there.',
                'ضيف محفظتك أو البنك باللي فيه دلوقتي، وكل حاجة بعد كده تتحسب منه.',
              ),
              action: t('Add an account', 'ضيف حساب'),
              onAction: () => openSheet<void>(context, const AccountForm()),
            )
          : RefreshIndicator(
              onRefresh: app.sync.run,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                children: [
                  _Left(left, app.currencyName, app.now),
                  SectionTitle(
                    t('Accounts', 'الحسابات'),
                    trailing: TextButton(
                      onPressed: () => openSheet<void>(context, const AccountForm()),
                      child: Text(t('Add', 'ضيف')),
                    ),
                  ),
                  PanelList(
                    indent: 16,
                    children: [
                      for (final a in accounts)
                        ListTile(
                          title: Text('${a['name']}'),
                          trailing: Text(
                            amountText(accountBalance(a, transactions, app.store.all('account_pockets'))),
                            style: context.type.titleMedium,
                          ),
                          onTap: () => openSheet<void>(context, AccountForm(account: a)),
                        ),
                    ],
                  ),
                  const _Bills(),
                  SectionTitle(
                    t('What moved', 'اللي اتحرك'),
                    trailing: Text(
                      t('${amountText(month)} spent this month', 'صرفت ${amountText(month)} الشهر ده'),
                      style: context.type.bodySmall,
                    ),
                  ),
                  if (shown.isEmpty)
                    Nothing(t('Nothing yet', 'لسه مفيش')),
                  for (final day in {for (final x in shown) x.day('date')!}) ...[
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 4, top: 12, bottom: 6),
                      child: Text(relativeDay(parseDay(day), app.now), style: context.type.bodySmall),
                    ),
                    PanelList(
                      indent: 16,
                      children: [
                        for (final x in shown.where((x) => x.day('date') == day)) _TransactionRow(x),
                      ],
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Left extends StatelessWidget {
  const _Left(this.left, this.currency, this.now);
  final LeftToSpend left;
  final String currency;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final payday = left.payday;
    Widget line(String label, double value) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.type.bodySmall)),
          Text(amountText(value), style: context.type.labelMedium),
        ],
      ),
    );
    return Panel(
      onTap: () => openSheet<void>(context, const PaydayForm()),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            payday == null
                ? t('Money at hand', 'معاك دلوقتي')
                : t('Left until payday, ${relativeDay(payday, now)}', 'فاضل لحد القبض، ${relativeDay(payday, now)}'),
            style: context.type.bodySmall,
          ),
          const SizedBox(height: 2),
          Text('${amountText(left.available)} $currency', style: context.type.displaySmall),
          const SizedBox(height: 8),
          if (payday == null)
            Text(
              t('Tap to set your payday and see what is really left.', 'دوس عشان تحدد يوم القبض وتعرف الفاضل بجد.'),
              style: context.type.bodySmall,
            )
          else ...[
            line(t('In your accounts', 'في حساباتك'), left.liquid),
            if (left.committed > 0) line(t('Bills before payday', 'فواتير قبل القبض'), -left.committed),
            if (left.buffer > 0) line(t('Kept aside', 'متشالين على جنب'), -left.buffer),
          ],
        ],
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow(this.row);
  final Item row;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final category = app.store.find('finance_categories', row.text('category_id'));
    final account = app.store.find('accounts', row.text('account_id'));
    final note = (row.text('description') ?? '').trim();
    final name = category?.text('name');
    final amount = toDouble(row['amount']);
    return ListTile(
      title: Text(note.isNotEmpty ? note : name ?? (amount < 0 ? t('Spending', 'مصروف') : t('Money in', 'فلوس داخلة'))),
      subtitle: Text(
        [if (note.isNotEmpty) ?name, ?account?.text('name')].join(' · '),
        style: context.type.bodySmall,
      ),
      trailing: Text(amountText(amount, sign: amount > 0), style: context.type.titleMedium),
      onTap: () => openSheet<void>(context, TransactionForm(row: row)),
    );
  }
}

class _Bills extends StatelessWidget {
  const _Bills();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final bills = app.store.all('recurring_costs').where((c) => c['active'] != false).toList()
      ..sort((a, b) => '${a['next_due_date']}'.compareTo('${b['next_due_date']}'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          t('Bills', 'الفواتير'),
          trailing: TextButton(
            onPressed: () => openSheet<void>(context, const BillForm()),
            child: Text(t('Add', 'ضيف')),
          ),
        ),
        if (bills.isNotEmpty)
          PanelList(
            indent: 16,
            children: [
              for (final c in bills)
                ListTile(
                  title: Text('${c['name']}'),
                  subtitle: Text(
                    '${relativeDay(parseDay(c.day('next_due_date')!), app.now)} · ${amountText(toDouble(c['amount']).abs())}',
                    style: context.type.bodySmall,
                  ),
                  trailing: FilledButton.tonal(
                    style: FilledButton.styleFrom(minimumSize: const Size(64, 42)),
                    onPressed: () {
                      final account =
                          app.store.find('accounts', c.text('account_id')) ?? app.usualAccount;
                      if (account == null) return;
                      final undo = app.payBill(c, account);
                      HapticFeedback.mediumImpact();
                      say(
                        context,
                        t('Paid from ${account['name']}', 'اتدفعت من ${account['name']}'),
                        undo: undo,
                      );
                    },
                    child: Text(t('Paid', 'اتدفعت')),
                  ),
                  onTap: () => openSheet<void>(context, BillForm(bill: c)),
                ),
            ],
          ),
      ],
    );
  }
}

/// Reads "1,250.50" and "١٢٥٠"; null when it isn't an amount.
double? readAmount(String text) {
  final plain = text
      .replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x0660}')
      .replaceAll('٫', '.')
      .replaceAll(RegExp(r'[,٬\s]'), '');
  final v = double.tryParse(plain);
  return v == null || !v.isFinite || v < 0 ? null : v;
}

String _plain(Object? v) {
  final d = toDouble(v).abs();
  return d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(2);
}

class AmountField extends StatelessWidget {
  const AmountField(this.controller, {super.key, this.onChanged, this.autofocus = false, this.hint});
  final TextEditingController controller;
  final VoidCallback? onChanged;
  final bool autofocus;
  final String? hint;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    style: context.type.headlineSmall,
    onChanged: (_) => onChanged?.call(),
    decoration: InputDecoration(
      hintText: hint ?? '0',
      suffixText: context.read<AppModel>().currencyName,
    ),
  );
}

Widget _deleteButton(BuildContext context, String table, Item row) => IconButton(
  tooltip: t('Delete', 'امسح'),
  icon: const Icon(Icons.delete_outline_rounded),
  onPressed: () {
    final undo = context.read<AppModel>().remove(table, row);
    say(context, t('Deleted', 'اتمسح'), undo: undo);
    Navigator.pop(context);
  },
);

class TransactionForm extends StatefulWidget {
  const TransactionForm({super.key, this.row});
  final Item? row;

  @override
  State<TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends State<TransactionForm> {
  late final AppModel _app = context.read<AppModel>();
  late final _amount = TextEditingController(text: widget.row == null ? '' : _plain(widget.row!['amount']));
  late final _note = TextEditingController(text: widget.row?.text('description'));
  late String _kind = toDouble(widget.row?['amount'] ?? -1) < 0 ? 'expense' : 'income';
  late String? _category = widget.row?.text('category_id');
  late String? _account = widget.row?.text('account_id') ?? _app.usualAccount?.id;
  late String _day = widget.row?.day('date') ?? _app.today;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final value = readAmount(_amount.text)!;
    final row = widget.row;
    if (row == null) {
      _app.addMoney(
        amount: value,
        kind: _kind,
        note: _note.text,
        account: _app.store.find('accounts', _account)!,
        category: _category,
        day: _day,
      );
    } else {
      _app.store.update('transactions', row.id, {
        'amount': signedAmount(value, _kind),
        'kind': _kind,
        'description': _note.text.trim().isEmpty ? null : _note.text.trim(),
        'category_id': _category,
        // A pocket belongs to one account.
        if (_account != row['account_id']) ...{'account_id': _account, 'pocket_id': null},
        'date': _day,
      });
    }
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final categories = _app.store.all('finance_categories').where((c) => c['kind'] == _kind).toList()
      ..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
    final value = readAmount(_amount.text);
    return SheetBody(
      title: row == null ? t('Add money', 'سجّل فلوس') : t('Edit', 'عدّل'),
      trailing: row == null ? null : _deleteButton(context, 'transactions', row),
      children: [
        Choices<String>(
          options: {'expense': t('Spent', 'صرفت'), 'income': t('Came in', 'دخلت')},
          value: _kind,
          onChanged: (v) => setState(() {
            _kind = v;
            _category = null;
          }),
        ),
        const SizedBox(height: 10),
        AmountField(_amount, autofocus: row == null, onChanged: () => setState(() {})),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          decoration: InputDecoration(hintText: t('What for?', 'على إيه؟')),
        ),
        if (categories.isNotEmpty) ...[
          FieldLabel(t('Category', 'النوع')),
          Choices<String?>(
            options: {for (final c in categories) c.id: '${c['name']}'},
            value: _category,
            onChanged: (v) => setState(() => _category = _category == v ? null : v),
          ),
        ],
        FieldLabel(t('Account', 'الحساب')),
        Choices<String?>(
          options: {for (final a in _app.accounts) a.id: '${a['name']}'},
          value: _account,
          onChanged: (v) => setState(() => _account = v),
        ),
        FieldLabel(t('Day', 'اليوم')),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ActionChip(
            avatar: const Icon(Icons.calendar_today_rounded, size: 16),
            label: Text(relativeDay(parseDay(_day), _app.now)),
            onPressed: () async {
              final picked = await pickDay(context, _day);
              if (picked != null) setState(() => _day = picked);
            },
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: value == null || value == 0 || _account == null ? null : _save,
          child: Text(t('Save', 'احفظ')),
        ),
      ],
    );
  }
}

class AccountForm extends StatefulWidget {
  const AccountForm({super.key, this.account});
  final Item? account;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  late final _name = TextEditingController(text: widget.account?.text('name'));
  late final _opening = TextEditingController(
    text: widget.account == null ? '' : _plain(widget.account!['opening_balance']),
  );
  late String _type = widget.account?.text('type') ?? 'cash';
  late bool _counts = widget.account?['counts_toward_spendable'] != false;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final account = widget.account;
    final opening = _opening.text.trim().isEmpty ? 0.0 : readAmount(_opening.text);
    return SheetBody(
      title: account == null ? t('New account', 'حساب جديد') : t('Account', 'حساب'),
      children: [
        TextField(
          controller: _name,
          autofocus: account == null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: t('Wallet, bank…', 'المحفظة، البنك…')),
        ),
        FieldLabel(t('Kind', 'نوعه')),
        Choices<String>(
          options: {
            'cash': t('Cash', 'كاش'),
            'checking': t('Bank', 'بنك'),
            'savings': t('Savings', 'توفير'),
            'credit': t('Credit card', 'كريدت كارد'),
          },
          value: _type,
          onChanged: (v) => setState(() => _type = v),
        ),
        FieldLabel(
          account == null ? t('What is in it now', 'فيه كام دلوقتي') : t('What it started with', 'بدأ بكام'),
        ),
        // Only the amount is edited here; a credit card that starts owing keeps its sign.
        AmountField(_opening, onChanged: () => setState(() {})),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t('Counts in what I can spend', 'يتحسب في اللي أقدر أصرفه')),
          value: _counts,
          onChanged: (v) => setState(() => _counts = v),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _name.text.trim().isEmpty || opening == null
              ? null
              : () {
                  final before = toDouble(account?['opening_balance']);
                  final values = {
                    'name': _name.text.trim(),
                    'type': _type,
                    'opening_balance': before < 0 ? -opening : opening,
                    'counts_toward_spendable': _counts,
                  };
                  account == null
                      ? app.store.insert('accounts', {...values, 'active': true, 'currency': app.currency})
                      : app.store.update('accounts', account.id, values);
                  Navigator.pop(context);
                },
          child: Text(t('Save', 'احفظ')),
        ),
        if (account != null)
          TextButton(
            // Hidden, not deleted: deleting would take its history with it.
            onPressed: () {
              app.store.update('accounts', account.id, {'active': false});
              say(
                context,
                t('Hidden. Its history is kept.', 'اختفى. تاريخه محفوظ.'),
                undo: () => app.store.update('accounts', account.id, {'active': true}),
              );
              Navigator.pop(context);
            },
            child: Text(t('Hide this account', 'اخفي الحساب ده')),
          ),
      ],
    );
  }
}

class PaydayForm extends StatefulWidget {
  const PaydayForm({super.key});

  @override
  State<PaydayForm> createState() => _PaydayFormState();
}

class _PaydayFormState extends State<PaydayForm> {
  late final AppModel _app = context.read<AppModel>();
  late final Item? _config = _app.store.all('payday_config').firstOrNull;
  late int _day = toInt(_config?['pay_day']) ?? 1;
  late final _buffer = TextEditingController(
    text: _config?['safety_buffer'] == null ? '' : _plain(_config!['safety_buffer']),
  );

  @override
  void dispose() {
    _buffer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: t('Payday', 'يوم القبض'),
    children: [
      if (_config?['schedule'] == 'interval')
        Text(
          t(
            'You are paid every few weeks. Saving here changes it to a day of the month.',
            'بتقبض كل كام أسبوع. لو حفظت من هنا هيبقى يوم ثابت في الشهر.',
          ),
          style: context.type.bodySmall,
        ),
      FieldLabel(t('Day of the month', 'يوم كام في الشهر')),
      DropdownButtonFormField<int>(
        initialValue: _day,
        items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
        onChanged: (v) => setState(() => _day = v ?? _day),
      ),
      FieldLabel(t('Keep aside, if you like', 'تحب تشيل كام على جنب؟')),
      AmountField(_buffer, onChanged: () => setState(() {})),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: _buffer.text.trim().isNotEmpty && readAmount(_buffer.text) == null
            ? null
            : () {
                _app.store.upsert('payday_config', (_) => true, const {}, {
                  'schedule': 'monthly',
                  'pay_day': _day,
                  'safety_buffer': readAmount(_buffer.text),
                });
                Navigator.pop(context);
              },
        child: Text(t('Save', 'احفظ')),
      ),
    ],
  );
}

class BillForm extends StatefulWidget {
  const BillForm({super.key, this.bill});
  final Item? bill;

  @override
  State<BillForm> createState() => _BillFormState();
}

class _BillFormState extends State<BillForm> {
  late final AppModel _app = context.read<AppModel>();
  late final _name = TextEditingController(text: widget.bill?.text('name'));
  late final _amount = TextEditingController(text: widget.bill == null ? '' : _plain(widget.bill!['amount']));
  late String _day = widget.bill?.day('next_due_date') ?? _app.today;
  late (int, String) _every = widget.bill == null ? (1, 'month') : recurringInterval(widget.bill!);
  late String? _account = widget.bill?.text('account_id') ?? _app.usualAccount?.id;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  String _label((int, String) e) => switch (e) {
    (1, 'day') => t('Every day', 'كل يوم'),
    (1, 'week') => t('Every week', 'كل أسبوع'),
    (1, 'month') => t('Every month', 'كل شهر'),
    (1, 'year') => t('Every year', 'كل سنة'),
    (final n, 'day') => t('Every $n days', 'كل $n يوم'),
    (final n, 'week') => t('Every $n weeks', 'كل $n أسابيع'),
    (final n, 'year') => t('Every $n years', 'كل $n سنين'),
    (final n, _) => t('Every $n months', 'كل $n شهور'),
  };

  @override
  Widget build(BuildContext context) {
    final bill = widget.bill;
    final value = readAmount(_amount.text);
    return SheetBody(
      title: bill == null ? t('New bill', 'فاتورة جديدة') : t('Bill', 'فاتورة'),
      trailing: bill == null ? null : _deleteButton(context, 'recurring_costs', bill),
      children: [
        TextField(
          controller: _name,
          autofocus: bill == null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: t('Internet, rent…', 'النت، الإيجار…')),
        ),
        const SizedBox(height: 10),
        AmountField(_amount, onChanged: () => setState(() {})),
        FieldLabel(t('How often', 'كل قد إيه')),
        Choices<(int, String)>(
          options: {
            for (final e in {(1, 'week'), (1, 'month'), (3, 'month'), (1, 'year'), _every}) e: _label(e),
          },
          value: _every,
          onChanged: (v) => setState(() => _every = v),
        ),
        FieldLabel(t('Next one', 'الجاية')),
        DayChoice(value: _day, allowNone: false, onChanged: (v) => setState(() => _day = v!)),
        FieldLabel(t('Paid from', 'بتتدفع من')),
        Choices<String?>(
          options: {for (final a in _app.accounts) a.id: '${a['name']}'},
          value: _account,
          onChanged: (v) => setState(() => _account = v),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _name.text.trim().isEmpty || value == null || value == 0
              ? null
              : () {
                  final values = {
                    'name': _name.text.trim(),
                    'amount': -value,
                    'next_due_date': _day,
                    'next_due_at': '${_day}T00:00:00',
                    'interval_count': _every.$1,
                    'interval_unit': _every.$2,
                    'frequency': legacyFrequency(_every),
                    'account_id': _account,
                  };
                  bill == null
                      ? _app.store.insert('recurring_costs', {...values, 'active': true})
                      : _app.store.update('recurring_costs', bill.id, values);
                  Navigator.pop(context);
                },
          child: Text(t('Save', 'احفظ')),
        ),
      ],
    );
  }
}
