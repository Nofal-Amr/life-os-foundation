/// What you type or say, understood. A port of the website's src/data/capture.ts,
/// kept rule for rule (test/capture_test.dart holds the website's own examples):
/// "120 lunch" is spending, "+500 bonus" is income, "مذاكرة الساعة 5، جيم الساعة 7"
/// is two tasks at those hours, and "بعد العصر" is that day's own prayer time.
/// Plain rules, no guessing: the preview shows what will be saved, and an hour
/// that could be morning or evening is asked.
library;

import 'dates.dart';
import 'ramadan.dart';

/// The five prayer times of a day (yyyy-MM-dd), or null when there's no location.
typedef PrayerClock = Map<String, DateTime>? Function(String isoDate);

/// "After Asr" with no number: long enough to have prayed.
const nearPrayerMinutes = 20;

sealed class Capture {
  const Capture();
}

class MoneyCapture extends Capture {
  const MoneyCapture(this.amount, this.note, {required this.income});
  final double amount;
  final String note;
  final bool income;
}

class TaskCapture extends Capture {
  const TaskCapture({
    required this.title,
    this.due,
    this.time,
    this.ask = false,
    this.nearPrayer,
    this.nearMinutes,
    this.noPrayerTimes = false,
    this.aside = false,
  });

  final String title;
  final String? due;

  /// "HH:mm" on the due day, when an hour was said.
  final String? time;

  /// Could be morning or evening: [time] is the morning one until the user picks.
  final bool ask;

  /// The time comes from this prayer on that day.
  final String? nearPrayer;
  final int? nearMinutes;

  /// A prayer was said but its time isn't known here: the words stay in the title.
  final bool noPrayerTimes;

  /// Reads like thinking aloud: left out unless the user adds it.
  final bool aside;

  TaskCapture withTime(String value) => TaskCapture(
    title: title,
    due: due,
    time: value,
    nearPrayer: nearPrayer,
    nearMinutes: nearMinutes,
    noPrayerTimes: noPrayerTimes,
    aside: aside,
  );
}

/* ------------------------------- words -------------------------------- */

class _Token {
  const _Token(this.raw, this.n);
  final String raw;
  final String n;
}

enum _Period { am, noon, pm, night }

const _number = r'(\d+(?:[.,]\d{1,2})?)';

/// Arabic-Indic digits to plain ones, so "١٢٠ غدا" works too.
String _plainDigits(String text) => text.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
  final code = m[0]!.codeUnitAt(0);
  return String.fromCharCode(48 + code - (code >= 0x06f0 ? 0x06f0 : 0x0660));
});

/// One spelling for matching only: أ/إ/آ → ا, ة → ه, ى → ي, no vowel marks.
String _norm(String word) => word
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'[.!?؟]+$'), '');

List<_Token> _tokenize(String text) =>
    [for (final raw in text.split(RegExp(r'\s+'))) if (raw.isNotEmpty) _Token(raw, _norm(raw))];

String _words(List<_Token> tokens) => tokens.map((t) => t.raw).join(' ');
String _norms(List<_Token> tokens) => tokens.map((t) => t.n).join(' ');
String _n(List<_Token> tokens, int i) => i >= 0 && i < tokens.length ? tokens[i].n : '';

const _hours = {
  'واحده': 1, 'الواحده': 1, 'اتنين': 2, 'اثنين': 2, 'تلاته': 3, 'ثلاثه': 3, 'اربعه': 4,
  'خمسه': 5, 'سته': 6, 'سبعه': 7, 'تمانيه': 8, 'تمنيه': 8, 'ثمانيه': 8, 'تسعه': 9,
  'عشره': 10, 'حداشر': 11, 'اتناشر': 12, 'اطناشر': 12, //
};
const _fractions = {
  'ونص': 30, 'ونصف': 30, 'وربع': 15, 'وتلت': 20, 'وثلث': 20, 'وخمسه': 5, 'وعشره': 10, //
};
const _less = {'ربع': 15, 'تلت': 20, 'ثلث': 20, 'خمسه': 5, 'عشره': 10};

const _periods = {
  'am': _Period.am, 'ص': _Period.am, 'الصبح': _Period.am, 'صباحا': _Period.am, 'الفجر': _Period.am,
  'الضهر': _Period.noon, 'الظهر': _Period.noon,
  'pm': _Period.pm, 'م': _Period.pm, 'العصر': _Period.pm, 'المغرب': _Period.pm,
  'المسا': _Period.pm, 'مساء': _Period.pm,
  'بالليل': _Period.night, 'بليل': _Period.night, 'ليلا': _Period.night, //
};

/// Period words that are never the thing itself (unlike "صلاة العصر").
const _plainPeriods = {'الصبح', 'صباحا', 'بالليل', 'بليل', 'ليلا', 'مساء'};

/// "الفطار" is sunset in Ramadan and breakfast the rest of the year (see [_readTokens]).
const _iftar = '<iftar>';
const _iftarWords = {'الفطار', 'الافطار', 'iftar'};
const _taraweeh = {'التراويح', 'taraweeh', 'tarawih'};

/// "After taraweeh" has no time of its own: mosques differ. It's counted from
/// Isha, and the preview says so before anything is saved.
const taraweehMinutes = 90;
const _prayers = {
  'الفجر': 'fajr', 'الضهر': 'dhuhr', 'الظهر': 'dhuhr', 'العصر': 'asr', 'المغرب': 'maghrib',
  'العشا': 'isha', 'العشاء': 'isha', 'fajr': 'fajr', 'dhuhr': 'dhuhr', 'duhr': 'dhuhr',
  'zuhr': 'dhuhr', 'asr': 'asr', 'maghrib': 'maghrib', 'isha': 'isha',
  _iftar: 'maghrib', 'التراويح': 'isha', 'taraweeh': 'isha', 'tarawih': 'isha', //
};

/// What a prayer says about an hour beside it: "الساعة 5 بعد الضهر".
const _prayerPeriod = {
  'fajr': _Period.am, 'dhuhr': _Period.noon, 'asr': _Period.pm, 'maghrib': _Period.pm,
  'isha': _Period.night, //
};
const _timeMarkers = {'الساعه', 'at', '@', 'by'};
const _beforeTime = {'علي', 'ع', 'في', 'من'};

const _today = {'today', 'النهارده', 'انهارده', 'اليوم'};
const _tonight = {'tonight', 'الليله', 'الليلادي'};
const _tomorrow = {'tomorrow', 'tmrw', 'بكره', 'بكرا', 'غدا'};
const _enDays = {
  'sunday': 0, 'sun': 0, 'monday': 1, 'mon': 1, 'tuesday': 2, 'tue': 2, 'wednesday': 3, 'wed': 3,
  'thursday': 4, 'thu': 4, 'friday': 5, 'fri': 5, 'saturday': 6, 'sat': 6, //
};
const _arDays = {
  'الاحد': 0, 'الحد': 0, 'الاتنين': 1, 'الاثنين': 1, 'التلات': 2, 'الثلاثاء': 2, 'التلاتاء': 2,
  'الاربع': 3, 'الاربعاء': 3, 'الخميس': 4, 'الجمعه': 5, 'السبت': 6, //
};

/// These also mean "the limit", "both", "the three", "the four": only days after "يوم".
const _needsYom = {'الحد', 'الاتنين', 'التلات', 'الاربع'};
const _next = {'الجاي', 'الجايه', 'القادم'};

/// A number of these is a duration or a count, never money.
final _unit = RegExp(
  r'^(am|pm|h|min|mins|minutes?|hours?|days?|times|kg|km|ص|م|دقيقه|دقايق|دقائق|ساعه|ساعات|ايام|يوم|مرات|كيلو)$',
);
final _arabic = RegExp('[\u0600-\u06FF]');

/* -------------------------------- time -------------------------------- */

class _Time {
  const _Time({
    this.hour = 0,
    this.minute = 0,
    this.period,
    this.exact = false,
    required this.start,
    required this.end,
    this.prayer,
    this.minutes = 0,
    this.friday = false,
  });

  final int hour, minute, start, end;
  final _Period? period;
  final bool exact;

  /// Set when the time is a prayer's: [hour] and [minute] don't count then.
  final String? prayer;
  final int minutes;

  /// "بعد صلاة الجمعة": the day is said too.
  final bool friday;
  bool get near => prayer != null;
}

/// `lasts`: minutes the prayer itself takes, when "after" is counted from an earlier one.
typedef _PrayerWords = ({String prayer, bool before, bool friday, int end, int lasts});
typedef _Distance = ({int minutes, int end});

final _side = RegExp(r'^(?:و?(بعد|قبل)|(after|before))$');

/// "بعد العصر", "قبل صلاة المغرب", "وبعد العشا", "after asr".
_PrayerWords? _prayerAt(List<_Token> tokens, int i) {
  final side = _side.firstMatch(_n(tokens, i));
  if (side == null) return null;
  final before = side[1] == 'قبل' || side[2] == 'before';
  var at = i + 1;
  final named = const {'صلاه', 'اذان'}.contains(_n(tokens, at));
  if (named) at += 1;
  final word = _n(tokens, at);
  // "بعد الجمعة" is after the day; only "بعد صلاة الجمعة" is after the prayer.
  if (named && word == 'الجمعه') return (prayer: 'dhuhr', before: before, friday: true, end: at + 1, lasts: 0);
  final prayer = _prayers[word];
  if (prayer == null) return null;
  final lasts = !before && _taraweeh.contains(word) ? taraweehMinutes : 0;
  return (prayer: prayer, before: before, friday: false, end: at + 1, lasts: lasts);
}

final _minutes = RegExp(r'^(دقيقه|دقايق|دقائق|min|mins|minutes?)$');
final _count = RegExp(r'^\d{1,3}$');
final _joined = RegExp(r'^ب(\d{1,3}|\p{L}+)$', unicode: true);

/// How far from the prayer: "بساعة ونص", "بنص ساعة", "ب 10 دقايق", "بشوية", "على طول".
_Distance? _distanceAt(List<_Token> tokens, int i) {
  final word = _n(tokens, i);
  final next = _n(tokens, i + 1);
  if (word == 'بشويه') return (minutes: nearPrayerMinutes, end: i + 1);
  if (word == 'علطول') return (minutes: 0, end: i + 1);
  if (word == 'علي' && next == 'طول') return (minutes: 0, end: i + 2);
  if (word == 'بساعه' || word == 'بساعتين') {
    final hours = word == 'بساعه' ? 60 : 120;
    final extra = _fractions[next];
    return extra != null ? (minutes: hours + extra, end: i + 2) : (minutes: hours, end: i + 1);
  }
  final part = const {'بنص': 30, 'بربع': 15, 'بتلت': 20}[word];
  if (part != null && next == 'ساعه') return (minutes: part, end: i + 2);
  final at = word == 'ب' ? i + 1 : i;
  final count = word == 'ب' ? next : (_joined.firstMatch(word)?[1] ?? '');
  final minutes = _count.hasMatch(count)
      ? int.parse(count)
      : (const {'خمس': 5, 'عشر': 10}[count] ?? _hours[count]);
  if (minutes != null && minutes > 0 && _minutes.hasMatch(_n(tokens, at + 1))) {
    return (minutes: minutes, end: at + 2);
  }
  return null;
}

/// "30 minutes after asr", "an hour before maghrib": the distance said first.
_Distance? _distanceBefore(List<_Token> tokens, int i) {
  final word = _n(tokens, i);
  final next = _n(tokens, i + 1);
  if (_count.hasMatch(word) && _minutes.hasMatch(next)) return (minutes: int.parse(word), end: i + 2);
  if ((word == 'an' || word == '1') && next == 'hour') return (minutes: 60, end: i + 2);
  if (word == 'half' && next == 'an' && _n(tokens, i + 2) == 'hour') return (minutes: 30, end: i + 3);
  return null;
}

/// A time given by a prayer, starting at [i].
_Time? _nearPrayerAt(List<_Token> tokens, int i) {
  final early = _distanceBefore(tokens, i);
  // Only English says the distance first; "10 دقايق بعد العصر" is how long it takes.
  final lead = early != null && const {'after', 'before'}.contains(_n(tokens, early.end)) ? early : null;
  final said = _prayerAt(tokens, lead?.end ?? i);
  if (said == null) return null;
  final period = _prayerPeriod[said.prayer]!;
  // "بعد العصر الساعة 5": the hour is the time, the prayer only says which half of the day.
  if (!said.friday && lead == null && _timeMarkers.contains(_n(tokens, said.end))) {
    final clock = _clockAt(tokens, said.end);
    if (clock != null) {
      return _Time(
        hour: clock.hour,
        minute: clock.minute,
        period: clock.period ?? period,
        exact: clock.exact,
        start: i,
        end: clock.end,
      );
    }
  }
  final distance = lead == null ? _distanceAt(tokens, said.end) : null;
  var end = distance?.end ?? said.end;
  // "بعد العصر قبل المغرب" is one time, not two.
  if (!said.before && const {'قبل', 'before'}.contains(_n(tokens, end))) {
    end = _prayerAt(tokens, end)?.end ?? end;
  }
  final away = (lead ?? distance)?.minutes;
  final minutes = said.lasts > 0 ? said.lasts + (away ?? 0) : away ?? nearPrayerMinutes;
  return _Time(
    start: i,
    end: end,
    prayer: said.prayer,
    minutes: said.before ? -minutes : minutes,
    friday: said.friday,
  );
}

final _digits = RegExp(r'^(\d{1,2})(?::(\d{2}))?(am|pm|ص|م)?$');
final _spokenFraction = RegExp(r'^و(نص|نصف|ربع|تلت|ثلث)$');

/// An hour starting at [i]: "الساعة 5 ونص العصر", "at 5", "5:30pm", "7 الصبح".
_Time? _clockAt(List<_Token> tokens, int i) {
  var at = i;
  if (_beforeTime.contains(_n(tokens, at)) && _n(tokens, at + 1) == 'الساعه') at += 1;
  final marked = _timeMarkers.contains(_n(tokens, at));
  if (marked) at += 1;
  final word = _n(tokens, at);
  if (word.isEmpty) return null;

  int hour;
  var minute = 0;
  _Period? period;
  var exact = false;
  var clock = false;
  final digits = _digits.firstMatch(word);
  if (digits != null) {
    hour = int.parse(digits[1]!);
    clock = digits[2] != null;
    minute = int.parse(digits[2] ?? '0');
    if (digits[3] != null) period = _periods[digits[3]];
    exact = hour > 12 || hour == 0 || (clock && digits[1]!.startsWith('0'));
  } else if (_hours.containsKey(word)) {
    hour = _hours[word]!;
  } else {
    return null;
  }
  if (hour > 23 || minute > 59) return null;

  var end = at + 1;
  String next() => _n(tokens, end);
  // "الساعة 5 دقايق" isn't an hour.
  if (period == null && _unit.hasMatch(next()) && !_periods.containsKey(next())) return null;
  final spokenMinutes = marked || digits == null;
  if (!clock &&
      _fractions.containsKey(next()) &&
      (spokenMinutes || _spokenFraction.hasMatch(next()))) {
    minute = _fractions[next()]!;
    end += 1;
  } else if (!clock && next() == 'الا' && _less.containsKey(_n(tokens, end + 1))) {
    minute = 60 - _less[_n(tokens, end + 1)]!;
    hour = hour == 1 ? 12 : hour - 1;
    end += 2;
  }
  if (period == null && _periods.containsKey(next())) {
    period = _periods[next()];
    end += 1;
  } else if (period == null && next() == 'in' && _n(tokens, end + 1) == 'the') {
    final part = _n(tokens, end + 2);
    if (part == 'morning') period = _Period.am;
    if (part == 'afternoon' || part == 'evening') period = _Period.pm;
    if (period != null) end += 3;
  } else if (period == null && next() == 'at' && _n(tokens, end + 1) == 'night') {
    period = _Period.night;
    end += 2;
  }
  if (period == null) {
    final said = _prayerAt(tokens, end);
    // "الساعة 5 بعد الضهر". With no "الساعة", only the afternoon is said this way.
    if (said != null &&
        !said.friday &&
        (marked || clock || (said.prayer == 'dhuhr' && !said.before))) {
      period = _prayerPeriod[said.prayer];
      end = said.end;
    }
  }
  // A bare number is only an hour when something says so.
  if (!marked && !clock && period == null) return null;
  return _Time(hour: hour, minute: minute, period: period, exact: exact, start: i, end: end);
}

List<_Time> _findTimes(List<_Token> tokens) {
  final found = <_Time>[];
  for (var i = 0; i < tokens.length; i++) {
    final time = _clockAt(tokens, i) ?? _nearPrayerAt(tokens, i);
    if (time != null) {
      found.add(time);
      i = time.end - 1;
    }
  }
  return found;
}

/// "من 5 ل 7", "from 5 to 7": kept in the words, since only a start could be saved.
final _range = RegExp(
  r'(^| )(من|from) (الساعه )?\d{1,2}(:\d{2})?( (ص|م|am|pm))? ?(ل|لـ|لحد|الي|لغايه|حتي|to|until|till) ?(الساعه )?\d{1,2}',
);

/* -------------------------------- days -------------------------------- */

typedef _DayWord = ({int start, int end, DateTime date, bool tonight});

_DayWord? _dayAt(List<_Token> tokens, int i, DateTime today) {
  final word = _n(tokens, i);
  final after = _n(tokens, i + 1);
  _DayWord make(int length, DateTime date, [bool tonight = false]) =>
      (start: i, end: i + length, date: date, tonight: tonight);
  if (word == 'بعد' && (_tomorrow.contains(after) || after == 'غد')) {
    return _arabic.hasMatch(after) ? make(2, addDays(today, 2)) : null;
  }
  if (_today.contains(word)) return make(1, today);
  if (_tonight.contains(word)) return make(1, today, true);
  if (_tomorrow.contains(word)) return make(1, addDays(today, 1));

  final prefixed = const {'يوم', 'on', 'next'}.contains(word);
  final name = prefixed ? after : word;
  final day = _arDays[name] ?? _enDays[name];
  if (day == null || (_needsYom.contains(name) && word != 'يوم')) return null;
  var length = prefixed ? 2 : 1;
  if (_next.contains(_n(tokens, i + length))) length += 1;
  // "every Sunday", "كل يوم حد": still that day, but the words stay.
  return make(length, nextWeekday(today, day));
}

/// The day said in these words. It leaves the title only from an end of it, so
/// "خطة بكرة مع احمد" keeps its meaning. English days count at the ends only.
({_DayWord? day, List<_Token> rest, bool leads}) _takeDay(List<_Token> tokens, DateTime today) {
  for (var i = 0; i < tokens.length; i++) {
    final day = _dayAt(tokens, i, today);
    if (day == null) continue;
    final atStart = day.start == 0;
    final atEnd = day.end == tokens.length;
    final word = tokens[i].n;
    // In Egypt "غدا" at the start is lunch; "tomorrow" is بكرة.
    if (word == 'غدا' && !atEnd && !tokens[i].raw.contains('\u064B')) continue;
    if (!_arabic.hasMatch(word) && !atEnd && (!atStart || _enDays.containsKey(word))) continue;
    final partOfName = const {
      'every', 'كل', 'صلاه', 'خطبه', 'بعد', 'قبل', //
    }.contains(_n(tokens, i - 1));
    final rest = [...tokens.sublist(0, day.start), ...tokens.sublist(day.end)];
    final strip = (atStart || atEnd) && !partOfName && rest.isNotEmpty;
    return (day: day, rest: strip ? rest : tokens, leads: atStart);
  }
  return (day: null, rest: tokens, leads: false);
}

/* ------------------------------ splitting ------------------------------ */

/// Words that begin with و themselves, so it isn't "and".
final _startsWithWaw = RegExp(
  '^(ورش|واجب|وصل|وصول|ورق|ورد|وقت|وقف|ودي|وجب|وظيف|وزن|وزع|وضوء|ولد|ولاد|والد|وليد|وائل|وفاء|وسام|وثيق|وثائق|وكال|وكيل|وضب|وري|واحد|وحد|وشوش|وسط|وعد)',
);
final _intent = RegExp(r'^و?(عندي|محتاج|محتاجه|محتاجين|عايز|عايزه|عاوز|عاوزه|لازم)$');
const _then = {'وبعدين', 'بعدين', 'ثم', 'then'};
final _filler = RegExp(r'^(اوكي|اوك|طيب|طب|يعني|امم+|اه|ok|okay|so|um+|well)$');
final _thinking = RegExp(r"^و?(انا|مش|اصل|بحاول|باحاول|مثلا|i|i'm|im|not|maybe)$");

/// "وجيم" → "جيم" where a new item starts.
List<_Token> _dropAnd(List<_Token> tokens) {
  if (tokens.isEmpty) return tokens;
  final first = tokens.first;
  final rest = tokens.sublist(1);
  if (first.n == 'و' || first.n == 'and') return rest;
  if (first.n.length > 2 && first.n.startsWith('و') && !_startsWithWaw.hasMatch(first.n)) {
    return [_Token(first.raw.substring(1), first.n.substring(1)), ...rest];
  }
  return tokens;
}

/// Speech arrives without commas, so hours and "عندي/محتاج" also mark where items end.
List<List<_Token>> _splitClause(List<_Token> tokens, DateTime today) {
  final cuts = <int>{};
  for (var i = 1; i < tokens.length; i++) {
    final n = tokens[i].n;
    if (_then.contains(n) || (n.startsWith('و') && _intent.hasMatch(n))) cuts.add(i);
  }

  final times = _range.hasMatch(_norms(tokens)) ? const <_Time>[] : _findTimes(tokens);
  if (times.isNotEmpty) {
    final lead = tokens.sublist(0, times.first.start);
    final day = lead.isEmpty ? null : _dayAt(lead, 0, today);
    final timeFirst = lead.isEmpty || (day != null && day.end == lead.length);
    for (final (index, time) in times.indexed) {
      if (timeFirst) {
        if (index > 0) cuts.add(time.start);
        continue;
      }
      // "أذاكر بعد العصر وبعد المغرب أكلم ماما": this one opens the item after it.
      if (time.near && cuts.contains(time.start)) continue;
      var end = time.end;
      if (end < tokens.length) end = _dayAt(tokens, end, today)?.end ?? end;
      if (end >= tokens.length) continue;
      final next = tokens[end].n;
      final joined = next == 'and' || (next.startsWith('و') && !_startsWithWaw.hasMatch(next));
      if (joined || times.length > 1) cuts.add(end);
    }
  }

  final parts = <List<_Token>>[];
  var from = 0;
  for (final cut in cuts.toList()..sort()) {
    parts.add(tokens.sublist(from, cut));
    from = cut;
  }
  parts.add(tokens.sublist(from));
  return parts;
}

/* ------------------------------ one item ------------------------------ */

final _plusFirst = RegExp('^\\+\\s?$_number(?:\\s+(.+))?\$');
final _plusLast = RegExp('^(.+?)\\s+\\+\\s?$_number\$');
final _leading = RegExp('^$_number(?:\\s+(.+))?\$');
final _trailing = RegExp('^(.+?)\\s+$_number\$');
final _endsInMarker = RegExp(r'(^|\s)(at|by|in|on|الساعه)$');

double _amount(String value) => double.parse(value.replaceAll(',', '.'));

MoneyCapture? _readMoney(String text) {
  // "+500 bonus" / "bonus +500": money in.
  final first = _plusFirst.firstMatch(text);
  final last = _plusLast.firstMatch(text);
  if (first != null || last != null) {
    final value = _amount(first != null ? first[1]! : last![2]!);
    final note = (first != null ? first[2] : last![1]) ?? '';
    if (value > 0) return MoneyCapture(value, note.trim(), income: true);
  }
  // "120 lunch" / "lunch 120": money out, a number with words, nothing else.
  final leading = _leading.firstMatch(text);
  if (leading != null && !_unit.hasMatch(_norm((leading[2] ?? '').split(' ').first))) {
    final value = _amount(leading[1]!);
    if (value > 0) return MoneyCapture(value, (leading[2] ?? '').trim(), income: false);
  }
  final trailing = _trailing.firstMatch(text);
  if (trailing != null && !_endsInMarker.hasMatch(_norm(trailing[1]!))) {
    final value = _amount(trailing[2]!);
    if (value > 0) return MoneyCapture(value, trailing[1]!.trim(), income: false);
  }
  return null;
}

/// The hour on a 24-hour clock; both readings when nothing says which half of the day.
List<({int hour, bool nextDay})> _hoursOf(_Time time, _Period? period) {
  final hour = time.hour;
  List<({int hour, bool nextDay})> only(int value, [bool next = false]) => [
    (hour: value, nextDay: next),
  ];
  if (time.exact) return only(hour);
  switch (period) {
    case _Period.am:
      return only(hour % 12);
    case _Period.noon:
      return only(hour >= 10 ? hour : hour + 12);
    case _Period.pm:
      return only(hour % 12 + 12);
    // Night: 9 is 21:00; 12, 1 or 2 is already the next date.
    case _Period.night:
      return hour >= 5 && hour < 12 ? only(hour + 12) : only(hour % 12, true);
    case null:
      if (hour == 12) return only(12);
      return [(hour: hour, nextDay: false), (hour: hour + 12, nextDay: false)];
  }
}

({Capture? capture, DateTime? leadingDay}) _readItem(
  List<_Token> tokens,
  DateTime now,
  DateTime? inherited,
  PrayerClock? prayers,
) {
  final text = _words(tokens);
  final range = _range.hasMatch(_norms(tokens));
  final said = range ? null : _findTimes(tokens).firstOrNull;
  // With no prayer times here, "بعد العصر" stays in the words and no hour is made up.
  final noPrayerTimes = (said?.near ?? false) && prayers?.call(isoDay(now)) == null;
  final time = noPrayerTimes ? null : said;

  if (said == null && !range) {
    final spent = _readMoney(text);
    if (spent != null) return (capture: spent, leadingDay: null);
  }

  var period = time?.period;
  var rest = tokens;
  if (time != null) {
    var start = time.start;
    final before = _n(tokens, start - 1);
    if (period == null && _periods.containsKey(before) && before.length > 2) {
      period = _periods[before];
      if (_plainPeriods.contains(before)) start -= 1;
    }
    rest = [...tokens.sublist(0, start), ...tokens.sublist(time.end)];
  }
  final (:day, rest: titleTokens, :leads) = _takeDay(rest, now);
  final friday = (time?.friday ?? false)
      ? (now.weekday == DateTime.friday ? now : nextWeekday(now, 5))
      : null;
  if (day != null && day.tonight) period ??= _Period.night;

  var due = day?.date ?? inherited;
  String? clock;
  var ask = false;
  if (time != null && time.near) {
    DateTime at(DateTime date) =>
        prayers!(isoDay(date))![time.prayer]!.add(Duration(minutes: time.minutes));
    var when = at(day?.date ?? friday ?? inherited ?? now);
    // Said after it has gone by, with no day: the next one.
    if (!when.isAfter(now) && day == null && inherited == null) {
      when = at(addDays(friday ?? now, friday != null ? 7 : 1));
    }
    due = when;
    clock = hhmm(when);
  } else if (time != null) {
    final base = due ?? now;
    DateTime at(({int hour, bool nextDay}) option) => DateTime(
      base.year,
      base.month,
      base.day + (option.nextDay ? 1 : 0),
      option.hour,
      time.minute,
    );
    final options = _hoursOf(time, period);
    // On today's date, an hour that has gone by isn't the one meant.
    final ahead = options.where((o) => at(o).isAfter(now)).toList();
    final possible = ahead.isNotEmpty ? ahead : options;
    due = at(possible.first);
    // "الساعة 5" said late at night, with no day: tomorrow's.
    if (ahead.isEmpty && day == null && inherited == null) due = addDays(due, 1);
    clock = '${two(possible.first.hour)}:${two(time.minute)}';
    ask = possible.length > 1;
  }

  final stripped = _words(titleTokens).replaceAll(RegExp(r'^[\s.:-]+|[\s.:-]+$'), '');
  final title = stripped.isEmpty ? text : stripped;
  final aside =
      said == null &&
      day == null &&
      _thinking.hasMatch(_n(tokens, 0)) &&
      !tokens.any((t) => _intent.hasMatch(t.n));
  return (
    capture: title.isEmpty
        ? null
        : TaskCapture(
            title: title,
            due: due == null ? null : isoDay(due),
            time: clock,
            ask: ask,
            nearPrayer: time?.prayer,
            nearMinutes: time != null && time.near ? time.minutes : null,
            noPrayerTimes: noPrayerTimes,
            aside: aside,
          ),
    leadingDay: leads && day != null ? day.date : null,
  );
}

/* ------------------------------ the parser ------------------------------ */

String _clean(String input) => _plainDigits(input).trim();

// A comma between digits is a decimal ("12,5"), not a list.
final _separators = RegExp(r'\s*(?:[،؛;\n]|,(?!\d)|[.!?؟](?=\s))\s*');

/// The words, with "after iftar" read as after sunset while Ramadan is on.
List<_Token> _readTokens(String text, DateTime now) {
  final tokens = _tokenize(text);
  if (!tokens.any((t) => _iftarWords.contains(t.n)) || !nearRamadan(now)) return tokens;
  return [for (final t in tokens) _iftarWords.contains(t.n) ? _Token(t.raw, _iftar) : t];
}

/// Everything in what was typed or said, in order.
List<Capture> parseCaptures(String input, DateTime now, [PrayerClock? prayers]) {
  final items = <Capture>[];
  DateTime? inherited;
  for (final clause in _clean(input).split(_separators)) {
    if (clause.isEmpty) continue;
    for (final part in _splitClause(_readTokens(clause, now), now)) {
      var tokens = part;
      while (tokens.length > 1 &&
          (_filler.hasMatch(tokens.first.n) || _then.contains(tokens.first.n))) {
        tokens = tokens.sublist(1);
      }
      if (items.isNotEmpty) tokens = _dropAnd(tokens);
      if (tokens.isEmpty || (tokens.length == 1 && _filler.hasMatch(tokens.first.n))) continue;
      final read = _readItem(tokens, now, inherited, prayers);
      if (read.capture == null) continue;
      // "بكرة مذاكرة الساعة 5، جيم الساعة 7": the opening day covers what follows.
      if (read.leadingDay != null) inherited = read.leadingDay;
      items.add(read.capture!);
    }
  }
  return items;
}

/// The whole line as one item, however many it could be.
Capture? parseCapture(String input, DateTime now, [PrayerClock? prayers]) {
  final tokens = _readTokens(_clean(input), now);
  return tokens.isEmpty ? null : _readItem(tokens, now, null, prayers).capture;
}

/// The evening reading of an hour that was asked about.
String eveningOf(String time) {
  final p = time.split(':').map(int.parse).toList();
  return '${two(p[0] % 12 + 12)}:${two(p[1])}';
}
