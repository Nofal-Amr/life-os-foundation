import '../logic/dates.dart';
import 'row.dart';
import 'store.dart';
import 'strings.dart';

/// Sample data for "Try it first": a believable few weeks around today. It
/// stays on the phone and is never sent. In the language the app is in.
Map<String, List<Item>> demoData(DateTime now) {
  String day(int offset) => isoDay(addDays(now, offset));
  String at(int offset, String time) => atTime(day(offset), time).toUtc().toIso8601String();
  Item row(Item values) => {
    'id': Store.newId(),
    'created_at': at(-40, '09:00'),
    'updated_at': at(-1, '09:00'),
    ...values,
  };

  final work = row({'name': t('Work', 'الشغل'), 'status': 'active', 'priority': 'high', 'color': 'blue', 'due_date': day(10)});
  final home = row({'name': t('Home', 'البيت'), 'status': 'active', 'priority': 'medium', 'color': 'teal'});

  Item task(String title, Item values) =>
      row({'title': title, 'status': 'todo', 'priority': 'medium', 'position': 0, 'postponed_count': 0, ...values});
  final report = task(t('Send the quarterly report to Ahmed', 'ابعت تقرير الربع السنوي لأحمد'), {
    'due_date': day(0),
    'due_time': '11:00:00',
    'priority': 'high',
    'project_id': work.id,
  });
  final tasks = [
    report,
    task(t("Pull last quarter's numbers", 'هات أرقام الربع اللي فات'), {
      'parent_task_id': report.id,
      'status': 'completed',
      'completed_at': now.toUtc().toIso8601String(),
    }),
    task(t('Write the summary paragraph', 'اكتب فقرة الملخص'), {
      'parent_task_id': report.id,
      'position': 1,
      'estimated_minutes': 15,
      'estimate_unit': 'minutes',
    }),
    task(t('Call mom', 'كلم ماما'), {'due_date': day(0), 'due_time': '18:00:00'}),
    task(t('Renew car licence', 'جدد رخصة العربية'), {'due_date': day(2), 'project_id': home.id}),
    task(t('Book dentist appointment', 'احجز عند دكتور السنان'), {'due_date': day(-3)}),
    task(t('Prepare slides for Sunday', 'جهز شرايح اجتماع الأحد'), {
      'due_date': day(3),
      'due_time': '09:00:00',
      'priority': 'high',
      'project_id': work.id,
    }),
    task(t('Ask about the electricity meter', 'اسأل على عداد الكهربا'), {'status': 'inbox'}),
    task(t('Buy a gift for Mona', 'هات هدية لمنى'), {'due_date': day(5), 'priority': 'low'}),
    task(t('Clean the desk', 'رتب المكتب'), {
      'due_date': day(0),
      'status': 'completed',
      'completed_at': now.toUtc().toIso8601String(),
    }),
  ];

  final wallet = row({'name': t('Wallet', 'المحفظة'), 'type': 'cash', 'opening_balance': 4400, 'active': true, 'counts_toward_spendable': true, 'currency': 'EGP'});
  final bank = row({'name': t('Bank', 'البنك'), 'type': 'checking', 'opening_balance': 6200, 'active': true, 'counts_toward_spendable': true, 'currency': 'EGP'});
  Item category(String name, String color, [String kind = 'expense']) =>
      row({'name': name, 'kind': kind, 'color': color});
  final food = category(t('Food', 'أكل'), 'amber');
  final transport = category(t('Transport', 'مواصلات'), 'blue');
  final bills = category(t('Bills', 'فواتير'), 'violet');
  final salary = category(t('Salary', 'مرتب'), 'green', 'income');
  Item spend(num amount, Item c, Item account, String note, int back) => row({
    'kind': 'expense',
    'amount': -amount,
    'category_id': c.id,
    'account_id': account.id,
    'description': note,
    'date': day(-back),
    'created_at': at(-back, '13:00'),
  });
  final moves = [
    for (var b = 0; b < 25; b++) ...[
      if (b.isEven) spend(85 + (b * 37) % 140, food, wallet, b % 4 == 0 ? t('Groceries', 'بقالة') : t('Lunch', 'غدا'), b),
      if (b % 3 == 0) spend(40 + (b * 13) % 60, transport, wallet, t('Taxi', 'تاكسي'), b),
    ],
    spend(650, bills, bank, t('Electricity', 'كهربا'), 12),
    row({'kind': 'income', 'amount': 9500, 'category_id': salary.id, 'account_id': bank.id, 'description': t('Salary', 'المرتب'), 'date': day(-20)}),
  ];

  final habits = [
    for (final (name, color) in [
      (t('Read 10 pages', 'اقرا 10 صفحات'), 'violet'),
      (t('Walk 30 minutes', 'امشي نص ساعة'), 'teal'),
      (t('Sleep before midnight', 'نام قبل 12'), 'blue'),
    ])
      row({'name': name, 'color': color, 'active': true, 'frequency': 'daily', 'target': 1}),
  ];

  const statuses = ['on_time', 'jamaah', 'on_time', 'late', 'on_time'];
  final names = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
  return {
    'user_preferences': [
      row({'user_id': 'demo', 'currency': 'EGP', 'time_format': '12h', 'week_start': 6, 'enabled_modules': <String>[]}),
    ],
    'projects': [work, home],
    'tasks': tasks,
    'habits': habits,
    'habit_logs': [
      for (final (i, h) in habits.indexed)
        for (var b = 0; b < 20; b++)
          if ((b + i) % (i + 2) != 0) row({'habit_id': h.id, 'log_date': day(-b)}),
    ],
    'accounts': [wallet, bank],
    'finance_categories': [food, transport, bills, salary],
    'transactions': moves,
    'recurring_costs': [
      row({'name': t('Internet', 'النت'), 'amount': -450, 'active': true, 'frequency': 'monthly', 'next_due_date': day(8), 'account_id': bank.id, 'category_id': bills.id}),
      row({'name': t('Gym', 'الجيم'), 'amount': -600, 'active': true, 'frequency': 'monthly', 'next_due_date': day(4), 'account_id': bank.id}),
    ],
    'payday_config': [
      row({'schedule': 'monthly', 'pay_day': addDays(now, 10).day, 'safety_buffer': 500}),
    ],
    'prayer_settings': [
      row({'user_id': 'demo', 'latitude': 30.0444, 'longitude': 31.2357, 'city': t('Cairo', 'القاهرة'), 'calc_method': 'Egyptian', 'asr_school': 'shafi'}),
    ],
    'prayer_logs': [
      for (var b = 0; b < 21; b++)
        for (final (i, name) in names.indexed)
          if (b == 0 ? i == 0 : (b * 3 + i) % 11 != 0)
            row({
              'prayer_date': day(-b),
              'prayer_name': name,
              'status': statuses[(b + i) % 5],
              'completed': true,
              'on_time': statuses[(b + i) % 5] != 'late',
            }),
    ],
    'events': [
      for (final (title, d, from, to) in [
        (t('Team stand-up', 'اجتماع الفريق'), 0, '10:00', '10:30'),
        (t('Client call', 'مكالمة العميل'), 0, '15:00', '16:00'),
        (t('Lunch with Omar', 'غدا مع عمر'), 1, '14:00', '15:30'),
        (t('Gym', 'جيم'), 2, '19:00', '20:00'),
      ])
        row({'title': title, 'start_at': at(d, from), 'end_at': at(d, to)}),
    ],
    'reminders': [
      row({'title': t('Water the plants', 'اسقي الزرع'), 'remind_at': at(0, '20:30'), 'repeat': 'daily'}),
    ],
    'notes': [
      row({'title': t('Ideas for the weekend', 'أفكار للويك إند'), 'body': t('Visit the Grand Egyptian Museum\nTry the new koshary place', 'نزور المتحف الكبير\nنجرب الكشري الجديد'), 'tags': <String>['idea'], 'pinned': true, 'archived': false}),
      row({'title': t('Groceries', 'طلبات البيت'), 'body': null, 'tags': <String>[], 'pinned': false, 'archived': false, 'checklist': [
        {'id': 'a', 'text': t('Milk', 'لبن'), 'done': true},
        {'id': 'b', 'text': t('Eggs', 'بيض'), 'done': false},
        {'id': 'c', 'text': t('Bread', 'عيش'), 'done': false},
      ]}),
    ],
  };
}
