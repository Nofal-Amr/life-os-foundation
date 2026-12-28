import 'dates.dart';

/// The first day of each Ramadan and its length, from the Umm al-Qura calendar
/// (the one the website reads from the browser). The moon can move it by a day.
const ramadans = {
  '2026-02-18': 30,
  '2027-02-08': 29,
  '2028-01-28': 29,
  '2029-01-16': 29,
  '2030-01-05': 30,
  '2030-12-26': 29,
  '2031-12-16': 29,
  '2032-12-04': 30,
  '2033-11-23': 30,
  '2034-11-12': 30,
  '2035-11-01': 30,
  '2036-10-21': 29,
  '2037-10-10': 30,
  '2038-09-30': 29,
  '2039-09-19': 30,
  '2040-09-08': 29,
  '2041-08-28': 30,
  '2042-08-17': 30,
  '2043-08-06': 30,
  '2044-07-26': 29,
  '2045-07-16': 29,
  '2046-07-05': 30,
};

/// Whether [now] is in Ramadan, or on the day before it.
bool nearRamadan(DateTime now) {
  final today = isoDay(now);
  return ramadans.entries.any((r) {
    final start = parseDay(r.key);
    return today.compareTo(isoDay(addDays(start, -1))) >= 0 &&
        today.compareTo(isoDay(addDays(start, r.value))) < 0;
  });
}
