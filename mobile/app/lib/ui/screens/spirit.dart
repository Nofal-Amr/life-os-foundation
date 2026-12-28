import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/dates.dart';
import '../../logic/prayer.dart';
import '../theme.dart';
import '../widgets.dart';

/// Prayer times, how each was prayed, azkar and tasbih.
class SpiritScreen extends StatefulWidget {
  const SpiritScreen({super.key});

  @override
  State<SpiritScreen> createState() => _SpiritScreenState();
}

class _SpiritScreenState extends State<SpiritScreen> {
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final date = addDays(dayOf(app.now), -_back);
    final day = isoDay(date);
    final times = app.prayersOn(day);
    final next = app.nextPrayer;
    final city = app.prayerSettings?.text('city');
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Spirit', 'العبادة')),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: t('City and method', 'المدينة وطريقة الحساب'),
            onPressed: () => openSheet<void>(context, const PrayerSettingsForm()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          if (!app.hasLocation)
            Nothing(
              t('Where are you?', 'إنت فين؟'),
              detail: t(
                'Prayer times are worked out on your phone from your city.',
                'المواقيت بتتحسب على موبايلك من مدينتك.',
              ),
              action: t('Set my city', 'حدد مدينتي'),
              onAction: () => openSheet<void>(context, const PrayerSettingsForm()),
            )
          else ...[
            Row(
              children: [
                IconButton(
                  onPressed: () => setState(() => _back++),
                  icon: const Icon(Icons.chevron_left_rounded),
                  tooltip: t('The day before', 'اليوم اللي قبله'),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        _back == 0 ? t('Today', 'النهارده') : longDay(date),
                        style: context.type.titleMedium,
                      ),
                      if (city != null) Text(city, style: context.type.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _back == 0 ? null : () => setState(() => _back--),
                  icon: const Icon(Icons.chevron_right_rounded),
                  tooltip: t('The day after', 'اليوم اللي بعده'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PanelList(
              indent: 16,
              children: [
                for (final name in prayerNames)
                  _PrayerRow(
                    name: name,
                    date: date,
                    at: times![name],
                    status: app.prayerStatus(day, name),
                    next: _back == 0 && next?.name == name && isoDay(next!.at) == day,
                    came: !times[name].isAfter(app.now),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6, top: 8),
              child: Text(
                t('Sunrise ${clockText(times!.sunrise)}', 'الشروق ${clockText(times.sunrise)}'),
                style: context.type.bodySmall,
              ),
            ),
          ],
          SectionTitle(t('Azkar', 'الأذكار')),
          PanelList(
            indent: 54,
            children: [
              for (final (kind, icon, name) in [
                ('morning', Icons.wb_sunny_outlined, t('Morning azkar', 'أذكار الصباح')),
                ('evening', Icons.nights_stay_outlined, t('Evening azkar', 'أذكار المساء')),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(name),
                  subtitle: _read(app, kind)
                      ? Text(t('Read today', 'اتقرت النهارده'), style: context.type.bodySmall)
                      : null,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openPage(context, AzkarScreen(kind, name)),
                ),
              ListTile(
                leading: const Icon(Icons.touch_app_outlined),
                title: Text(t('Tasbih', 'التسبيح')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openPage(context, const TasbihScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _read(AppModel app, String kind) =>
      app.store.all('dhikr_logs').any((l) => l['kind'] == kind && l.day('log_date') == app.today);
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.name,
    required this.date,
    required this.at,
    required this.status,
    required this.next,
    required this.came,
  });
  final String name;
  final DateTime date, at;
  final String? status;
  final bool next, came;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    return ListTile(
      minTileHeight: 62,
      title: Text(
        prayerLabel(name, date),
        style: context.type.titleMedium!.copyWith(color: next ? context.scheme.primary : null),
      ),
      subtitle: Text(
        next ? '${clockText(at)} · ${t('in', 'بعد')} ${durationText(at.difference(app.now))}' : clockText(at),
        style: context.type.bodySmall,
      ),
      trailing: !came
          ? null
          : status == null
          ? FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 42)),
              onPressed: () => _choose(context),
              child: Text(t('Log', 'سجّل')),
            )
          : Text(statusLabel(status!), style: context.type.labelMedium),
      onTap: came ? () => _choose(context) : null,
    );
  }

  void _choose(BuildContext context) {
    final app = context.read<AppModel>();
    openSheet<void>(
      context,
      Builder(
        builder: (context) => SheetBody(
          title: prayerLabel(name, date),
          children: [
            for (final s in prayerStatuses)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(statusLabel(s)),
                trailing: s == status ? const Icon(Icons.check_rounded) : null,
                onTap: () {
                  HapticFeedback.mediumImpact();
                  app.logPrayer(isoDay(date), name, s);
                  Navigator.pop(context);
                },
              ),
            if (status != null)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(t('Clear', 'شيل التسجيل')),
                onTap: () {
                  app.logPrayer(isoDay(date), name, null);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class PrayerSettingsForm extends StatefulWidget {
  const PrayerSettingsForm({super.key});

  @override
  State<PrayerSettingsForm> createState() => _PrayerSettingsFormState();
}

class _PrayerSettingsFormState extends State<PrayerSettingsForm> {
  late final _city = TextEditingController(
    text: context.read<AppModel>().prayerSettings?.text('city'),
  );
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work, String failed) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await work();
    } catch (_) {
      if (mounted) setState(() => _problem = failed);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _keep(double lat, double lon, String name, String? country) {
    if (!mounted) return;
    final app = context.read<AppModel>();
    app.savePrayerSettings({
      'latitude': lat,
      'longitude': lon,
      'city': name,
      // The usual method where they are, until they choose one.
      if (app.prayerSettings?['calc_method'] == null || app.prayerSettings?['city'] != name)
        'calc_method': _usual(country, lat, lon),
    });
    _city.text = name;
  }

  static String _usual(String? country, double lat, double lon) => switch (country) {
    'EG' => 'Egyptian',
    'SA' => 'UmmAlQura',
    'AE' => 'Dubai',
    'KW' => 'Kuwait',
    'QA' => 'Qatar',
    'TR' => 'Turkey',
    'PK' || 'IN' || 'BD' => 'Karachi',
    'US' || 'CA' => 'NorthAmerica',
    'SG' || 'MY' || 'ID' => 'Singapore',
    // Found by location alone, with no country name.
    null when lat > 22 && lat < 31.8 && lon > 25 && lon < 34.3 => 'Egyptian',
    _ => 'MuslimWorldLeague',
  };

  /// The same free place search the website uses. Only the city name is sent.
  Future<void> _find() => _run(() async {
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'count': '1',
      'language': arabic ? 'ar' : 'en',
      'format': 'json',
      'name': _city.text.trim(),
    });
    final r = await http.get(uri).timeout(const Duration(seconds: 15));
    final found = ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['results'] as List).first as Map;
    _keep(
      toDouble(found['latitude']),
      toDouble(found['longitude']),
      '${found['name']}',
      found['country_code'] as String?,
    );
  }, t("Couldn't find that city. Check the spelling and your internet.", 'مش لاقي المدينة دي. راجع الاسم والنت.'));

  /// The phone's own location, kept to about a kilometre: enough for prayer times.
  Future<void> _here() => _run(() async {
    var allowed = await Geolocator.checkPermission();
    if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
    if (allowed == LocationPermission.denied || allowed == LocationPermission.deniedForever) {
      throw Exception('not allowed');
    }
    final at = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: 25),
      ),
    );
    double round(double v) => (v * 100).round() / 100;
    _keep(round(at.latitude), round(at.longitude), t('My location', 'مكاني'), null);
  }, t("Couldn't get your location. Type your city instead.", 'ماقدرتش أجيب مكانك. اكتب مدينتك.'));

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final s = app.prayerSettings;
    return SheetBody(
      title: t('City and method', 'المدينة وطريقة الحساب'),
      children: [
        TextField(
          controller: _city,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _find(),
          decoration: InputDecoration(
            hintText: t('Your city', 'مدينتك'),
            suffixIcon: IconButton(
              icon: const Icon(Icons.search_rounded),
              tooltip: t('Find', 'دوّر'),
              onPressed: _busy ? null : _find,
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _busy ? null : _here,
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: Text(t('Use my location', 'استخدم مكاني')),
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_problem != null) Text(_problem!, style: context.type.bodySmall),
        if (app.hasLocation) ...[
          FieldLabel(t('Calculation method', 'طريقة الحساب')),
          DropdownButtonFormField<String>(
            initialValue: calcMethods.containsKey(s!['calc_method']) ? s.text('calc_method') : 'MuslimWorldLeague',
            isExpanded: true,
            items: [
              for (final MapEntry(:key, :value) in calcMethods.entries)
                DropdownMenuItem(
                  value: key,
                  child: Text(
                    key == 'Egyptian' ? t(value, 'الهيئة المصرية العامة للمساحة') : value,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => app.savePrayerSettings({'calc_method': v}),
          ),
          FieldLabel(t('Asr', 'العصر')),
          Choices<String>(
            options: {
              'shafi': t('Shafi, Maliki, Hanbali', 'شافعي، مالكي، حنبلي'),
              'hanafi': t('Hanafi', 'حنفي'),
            },
            value: s.text('asr_school') ?? 'shafi',
            onChanged: (v) => app.savePrayerSettings({'asr_school': v}),
          ),
        ],
        const SizedBox(height: 14),
        FilledButton(onPressed: () => Navigator.pop(context), child: Text(t('Done', 'تمام'))),
      ],
    );
  }
}

/// One zikr at a time; tap anywhere to count.
class AzkarScreen extends StatefulWidget {
  const AzkarScreen(this.kind, this.title, {super.key});
  final String kind, title;

  @override
  State<AzkarScreen> createState() => _AzkarScreenState();
}

class _AzkarScreenState extends State<AzkarScreen> {
  List<Map<String, dynamic>> _list = const [];
  int _at = 0, _count = 0;

  @override
  void initState() {
    super.initState();
    rootBundle.loadString('assets/azkar.json').then((raw) {
      final all = ((jsonDecode(raw) as Map)['azkar'] as List).cast<Map<String, dynamic>>();
      if (mounted) {
        setState(() => _list = all.where((z) => (z[widget.kind] ?? z['text']) != null).toList());
      }
    });
  }

  void _tap() {
    final target = _list[_at]['count'] as int;
    if (_count + 1 < target) {
      HapticFeedback.selectionClick();
      setState(() => _count++);
      return;
    }
    HapticFeedback.mediumImpact();
    if (_at + 1 < _list.length) {
      setState(() {
        _at++;
        _count = 0;
      });
      return;
    }
    final app = context.read<AppModel>();
    app.store.insert('dhikr_logs', {'log_date': app.today, 'kind': widget.kind, 'count': _list.length});
    say(context, t('Accepted, God willing', 'تقبّل الله'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return Scaffold(appBar: AppBar(title: Text(widget.title)));
    final z = _list[_at];
    final target = z['count'] as int;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (_at > 0)
            IconButton(
              icon: const Icon(Icons.undo_rounded),
              tooltip: t('Previous', 'اللي قبله'),
              onPressed: () => setState(() {
                _at--;
                _count = 0;
              }),
            ),
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(value: (_at + _count / target) / _list.length, minHeight: 3),
          Expanded(
            child: InkWell(
              onTap: _tap,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    children: [
                      Text(
                        '${z[widget.kind] ?? z['text']}',
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontFamily: 'Naskh', fontSize: 25, height: 2),
                      ),
                      if (z['source'] != null) ...[
                        const SizedBox(height: 12),
                        Text(_source('${z['source']}'), style: context.type.bodySmall),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 72)),
                  onPressed: _tap,
                  child: Text(
                    target == 1 ? t('Next', 'اللي بعده') : t('$_count of $target', '$_count من $target'),
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Al-Baqarah 2:255" in the language of the app.
String _source(String source) => !arabic
    ? source
    : source
          .replaceFirst('Al-Baqarah', 'البقرة')
          .replaceFirst('Al-Ikhlas', 'الإخلاص')
          .replaceFirst('Al-Falaq', 'الفلق')
          .replaceFirst('An-Nas', 'الناس');

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  static const _phrases = [
    'سبحان الله', 'الحمد لله', 'الله أكبر', 'لا إله إلا الله', 'أستغفر الله', 'سبحان الله وبحمده',
    'لا حول ولا قوة إلا بالله', 'اللهم صل وسلم على نبينا محمد', //
  ];
  late final AppModel _app = context.read<AppModel>();
  String _phrase = _phrases.first;
  int _count = 0;

  /// Whatever was counted is kept, also when the page is just closed.
  void _keep() {
    if (_count == 0) return;
    _app.store.insert('dhikr_logs', {
      'log_date': _app.today,
      'kind': 'tasbih',
      'count': _count,
      'label': _phrase,
    });
    _count = 0;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (popped, _) {
      if (popped) _keep();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(t('Tasbih', 'التسبيح'))),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 60,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final p in _phrases)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(p),
                        selected: p == _phrase,
                        onSelected: (_) => setState(() {
                          _keep();
                          _phrase = p;
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Semantics(
                button: true,
                label: t('Count', 'عدّ'),
                value: '$_count',
                child: InkWell(
                  onTap: () {
                    _count % 33 == 32 ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();
                    setState(() => _count++);
                  },
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _phrase,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontFamily: 'Naskh', fontSize: 30, height: 1.8),
                        ),
                        Text('$_count', style: context.type.displaySmall!.copyWith(fontSize: 88)),
                        Text(t('Tap anywhere', 'دوس في أي مكان'), style: context.type.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
