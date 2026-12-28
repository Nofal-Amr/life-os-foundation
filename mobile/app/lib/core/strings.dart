import 'package:intl/intl.dart';

/// The app speaks English and Egyptian Arabic. Both are written side by side
/// where they're used, so a line can't exist in one language only.
bool arabic = false;

String t(String en, String ar) => arabic ? ar : en;

String get _locale => arabic ? 'ar_EG' : 'en';

/// Western digits in both languages, as on the website.
String _digits(String s) =>
    s.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x0660}');

String _date(String pattern, DateTime d) => _digits(DateFormat(pattern, _locale).format(d));

String longDay(DateTime d) => _date(arabic ? 'EEEE، d MMMM' : 'EEEE, d MMMM', d);
String shortDay(DateTime d) => _date('d MMM', d);
String weekdayName(DateTime d) => _date('EEEE', d);
String weekdayShort(DateTime d) => arabic ? weekdayName(d).replaceFirst('ال', '') : _date('EEE', d);
String monthYear(DateTime d) => _date('MMMM yyyy', d);

/// Whether hours read "5:00 PM" (from the person's own setting).
bool twelveHour = true;

String clockText(DateTime d) {
  if (!twelveHour) return _date('HH:mm', d);
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  // The two parts must stay in this order inside right-to-left text.
  return arabic
      ? '$hour:$minute ${d.hour < 12 ? 'ص' : 'م'}'
      : '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

String clockOf(String hhmm) {
  final p = hhmm.split(':').map(int.parse).toList();
  return clockText(DateTime(2000, 1, 1, p[0], p[1]));
}

String amountText(double v, {bool sign = false}) {
  final whole = v.abs() == v.abs().roundToDouble();
  final text = NumberFormat(whole ? '#,##0' : '#,##0.00', 'en').format(v.abs());
  final mark = v < 0 ? '−' : (sign ? '+' : '');
  // Keeps the sign beside its number in Arabic.
  return '\u200E$mark$text';
}

String relativeDay(DateTime day, DateTime today) {
  final days = DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
  return switch (days) {
    0 => t('Today', 'النهارده'),
    1 => t('Tomorrow', 'بكره'),
    -1 => t('Yesterday', 'امبارح'),
    > 1 && < 7 => weekdayName(day),
    _ => shortDay(day),
  };
}

/// "in 2 h 15 min" as words.
String durationText(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (!arabic) return [if (h > 0) '$h h', if (m > 0 || h == 0) '$m min'].join(' ');
  final hours = switch (h) {
    0 => '',
    1 => 'ساعة',
    2 => 'ساعتين',
    <= 10 => '$h ساعات',
    _ => '$h ساعة',
  };
  final minutes = m >= 3 && m <= 10 ? '$m دقايق' : '$m دقيقة';
  if (h == 0) return minutes;
  return m == 0 ? hours : '$hours و$minutes';
}

String prayerLabel(String name, [DateTime? day]) {
  if (name == 'dhuhr' && day?.weekday == DateTime.friday) return t("Jumu'ah", 'الجمعة');
  return switch (name) {
    'fajr' => t('Fajr', 'الفجر'),
    'dhuhr' => t('Dhuhr', 'الظهر'),
    'asr' => t('Asr', 'العصر'),
    'maghrib' => t('Maghrib', 'المغرب'),
    'isha' => t('Isha', 'العشاء'),
    'sunnah_fajr' => t('Sunnah of Fajr', 'سنة الفجر'),
    'duha' => t('Duha', 'الضحى'),
    'witr' => t('Witr', 'الوتر'),
    _ => name,
  };
}

String statusLabel(String status) => switch (status) {
  'jamaah' => t('In jamaah', 'جماعة'),
  'on_time' => t('On time', 'في وقتها'),
  'clutch' => t('Near the end', 'قبل ما وقتها يخلص'),
  'late' => t('Later', 'بعد وقتها'),
  _ => t('Not prayed', 'ما اتصلتش'),
};
