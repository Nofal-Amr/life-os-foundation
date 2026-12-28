/// Calendar days as "yyyy-MM-dd" and hours as "HH:mm", the way the database keeps them.
library;

String two(int n) => n.toString().padLeft(2, '0');

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// A day as local midnight.
DateTime parseDay(String iso) {
  final p = iso.substring(0, 10).split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Adds calendar days (not 24-hour blocks, so a clock change never skips a day).
DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days, d.hour, d.minute, d.second);

String addDaysIso(String iso, int days) => isoDay(addDays(parseDay(iso), days));

/// Calendar days from [from] to [to].
int daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;

/// Same day of the month [months] later, or that month's last day (31 Jan, then 28 Feb).
DateTime addMonths(DateTime d, int months) {
  final last = DateTime(d.year, d.month + months + 1, 0).day;
  return DateTime(d.year, d.month + months, d.day < last ? d.day : last, d.hour, d.minute);
}

/// The next [weekday] (0 Sunday … 6 Saturday) strictly after [d].
DateTime nextWeekday(DateTime d, int weekday) {
  var delta = weekday - d.weekday % 7;
  if (delta <= 0) delta += 7;
  return addDays(d, delta);
}

/// A day and an "HH:mm" as one local moment.
DateTime atTime(String day, String time) {
  final d = parseDay(day);
  final p = time.split(':').map(int.parse).toList();
  return DateTime(d.year, d.month, d.day, p[0], p[1]);
}
