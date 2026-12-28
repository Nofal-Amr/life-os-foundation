/// The server tables this phone keeps a copy of.
///
/// [key] is what makes a row the same row on every device. Most tables use the
/// row's id. A log uses its own columns ("this habit on this day"), so one made
/// here offline and one made on the website for the same day become one row.
class SyncedTable {
  const SyncedTable(this.name, [this.key = const ['id']]);
  final String name;
  final List<String> key;
  bool get keyedById => key.length == 1 && key.first == 'id';
}

/// In the order they are sent: a row always goes after the rows it points to.
const syncedTables = [
  SyncedTable('user_preferences', ['user_id']),
  SyncedTable('profiles', ['user_id']),
  SyncedTable('projects'),
  SyncedTable('goals'),
  SyncedTable('tasks'),
  SyncedTable('habits'),
  SyncedTable('habit_logs', ['habit_id', 'log_date']),
  SyncedTable('events'),
  SyncedTable('reminders'),
  SyncedTable('notes'),
  SyncedTable('accounts'),
  SyncedTable('account_pockets'),
  SyncedTable('finance_categories'),
  SyncedTable('transactions'),
  SyncedTable('recurring_costs'),
  SyncedTable('payday_config'),
  SyncedTable('prayer_settings', ['user_id']),
  SyncedTable('prayer_logs', ['user_id', 'prayer_date', 'prayer_name']),
  SyncedTable('dhikr_logs'),
  SyncedTable('daily_reviews', ['user_id', 'review_date']),
];

final tableByName = {for (final t in syncedTables) t.name: t};
