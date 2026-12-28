import 'package:adhan_dart/adhan_dart.dart' as adhan;

import 'dates.dart';

/// Prayers: the five, their times, and how each was logged. Same rules as the
/// website (src/data/spirit.ts, src/lib/prayer.ts).
const prayerNames = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

const prayerStatuses = ['jamaah', 'on_time', 'clutch', 'late', 'missed'];

class PrayerDay {
  PrayerDay(this.times, this.sunrise, this.nextFajr);

  final Map<String, DateTime> times;
  final DateTime sunrise;
  final DateTime nextFajr;

  DateTime operator [](String prayer) => times[prayer]!;

  /// When each prayer's time runs out.
  DateTime endOf(String prayer) => switch (prayer) {
    'fajr' => sunrise,
    'dhuhr' => times['asr']!,
    'asr' => times['maghrib']!,
    'maghrib' => times['isha']!,
    _ => nextFajr,
  };
}

const calcMethods = {
  'MuslimWorldLeague': 'Muslim World League',
  'Egyptian': 'Egyptian General Authority',
  'Karachi': 'University of Islamic Sciences, Karachi',
  'UmmAlQura': 'Umm al-Qura, Makkah',
  'Dubai': 'Dubai',
  'MoonsightingCommittee': 'Moonsighting Committee',
  'NorthAmerica': 'ISNA (North America)',
  'Kuwait': 'Kuwait',
  'Qatar': 'Qatar',
  'Singapore': 'Singapore',
  'Turkey': 'Turkey',
  'Tehran': 'Tehran',
};

adhan.CalculationParameters _method(String? name) => switch (name) {
  'Egyptian' => adhan.CalculationMethodParameters.egyptian(),
  'Karachi' => adhan.CalculationMethodParameters.karachi(),
  'UmmAlQura' => adhan.CalculationMethodParameters.ummAlQura(),
  'Dubai' => adhan.CalculationMethodParameters.dubai(),
  'MoonsightingCommittee' => adhan.CalculationMethodParameters.moonsightingCommittee(),
  'NorthAmerica' => adhan.CalculationMethodParameters.northAmerica(),
  'Kuwait' => adhan.CalculationMethodParameters.kuwait(),
  'Qatar' => adhan.CalculationMethodParameters.qatar(),
  'Singapore' => adhan.CalculationMethodParameters.singapore(),
  'Turkey' => adhan.CalculationMethodParameters.turkiye(),
  'Tehran' => adhan.CalculationMethodParameters.tehran(),
  _ => adhan.CalculationMethodParameters.muslimWorldLeague(),
};

/// The prayer times of a day at saved coordinates, in the phone's own time zone.
PrayerDay prayerTimesFor(
  double latitude,
  double longitude,
  String? method,
  String? asrSchool,
  String isoDate,
) {
  final day = parseDay(isoDate);
  final params = _method(method)
    ..madhab = asrSchool == 'hanafi' ? adhan.Madhab.hanafi : adhan.Madhab.shafi;
  final t = adhan.PrayerTimes(
    coordinates: adhan.Coordinates(latitude, longitude),
    date: DateTime(day.year, day.month, day.day, 12),
    calculationParameters: params,
  );
  return PrayerDay(
    {
      'fajr': t.fajr.toLocal(),
      'dhuhr': t.dhuhr.toLocal(),
      'asr': t.asr.toLocal(),
      'maghrib': t.maghrib.toLocal(),
      'isha': t.isha.toLocal(),
    },
    t.sunrise.toLocal(),
    t.fajrAfter.toLocal(),
  );
}

/// Degrees from true north to the Kaaba.
double qiblaFrom(double latitude, double longitude) =>
    adhan.Qibla.qibla(adhan.Coordinates(latitude, longitude));
