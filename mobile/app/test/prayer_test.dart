// Fixtures come from the website's own library (adhan 4.4.6), so the phone and
// the website never show two different times for one prayer.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/logic/prayer.dart';

void main() {
  final rows = jsonDecode(File('test/fixtures/prayer_times.json').readAsStringSync()) as List;
  for (final r in rows.cast<Map<String, dynamic>>()) {
    test('${r['m']} ${r['s']} ${r['d']}', () {
      final day = prayerTimesFor(
        (r['lat'] as num).toDouble(),
        (r['lon'] as num).toDouble(),
        r['m'] as String,
        r['s'] as String,
        r['d'] as String,
      );
      final got = [day['fajr'], day.sunrise, day['dhuhr'], day['asr'], day['maghrib'], day['isha']];
      final want = (r['t'] as List).map((v) => DateTime.parse(v as String).toLocal());
      expect(got.map((d) => d.toUtc()).toList(), want.map((d) => d.toUtc()).toList());
    });
  }
}
