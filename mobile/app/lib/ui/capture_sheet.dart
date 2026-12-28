import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/app_model.dart';
import '../core/strings.dart';
import '../logic/capture.dart';
import '../logic/dates.dart';
import 'theme.dart';
import 'widgets.dart';

/// The one place to add things: say it or type it, see how it was understood,
/// then save it all at once.
class CaptureSheet extends StatefulWidget {
  const CaptureSheet({super.key, this.listen = false, this.text = ''});
  final bool listen;
  final String text;

  @override
  State<CaptureSheet> createState() => _CaptureSheetState();
}

class _CaptureSheetState extends State<CaptureSheet> {
  late final _text = TextEditingController(text: widget.text);
  final _speech = SpeechToText();
  bool _listening = false;
  String? _problem;

  /// What was written before the microphone opened.
  String _before = '';

  /// What the person changed on the preview, by item and its words.
  final _evening = <String>{};
  final _flipped = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.listen) WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
  }

  @override
  void dispose() {
    unawaited(_speech.cancel());
    _text.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    final app = context.read<AppModel>();
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    setState(() => _problem = null);
    bool ready;
    try {
      ready = await _speech.initialize(
        onStatus: (s) {
          if (mounted && (s == 'done' || s == 'notListening')) setState(() => _listening = false);
        },
        onError: (e) {
          if (mounted) {
            setState(() {
              _listening = false;
              _problem = _explain(e.errorMsg);
            });
          }
        },
      );
    } catch (_) {
      ready = false;
    }
    if (!mounted) return;
    if (!ready) {
      setState(
        () => _problem = t(
          'The microphone is not available. Allow it for Life OS in the phone settings, or type instead.',
          'المايك مش متاح. اسمح بيه لـ Life OS من إعدادات الموبايل، أو اكتب.',
        ),
      );
      return;
    }
    final prefix = app.speakArabic ? 'ar' : 'en';
    final wanted = app.speakArabic ? 'ar_EG' : 'en_US';
    final locales = await _speech.locales();
    final locale =
        locales.where((l) => l.localeId.replaceAll('-', '_') == wanted).firstOrNull ??
        locales.where((l) => l.localeId.startsWith(prefix)).firstOrNull;
    if (!mounted) return;
    unawaited(HapticFeedback.mediumImpact());
    _before = _text.text.trim();
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (r) {
        if (!mounted) return;
        // What was already written stays; the new words go after it.
        final text = [_before, r.recognizedWords].where((s) => s.isNotEmpty).join('، ');
        setState(() => _text.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)));
      },
      listenOptions: SpeechListenOptions(
        localeId: locale?.localeId ?? wanted,
        listenMode: ListenMode.dictation,
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 6),
      ),
    );
  }

  String _explain(String code) => switch (code) {
    'error_no_match' || 'error_speech_timeout' => t(
      "I didn't catch that. Tap the microphone and try again.",
      'ماسمعتش حاجة. دوس على المايك وجرب تاني.',
    ),
    'error_network' || 'error_network_timeout' => t(
      'Listening needs internet on this phone. You can type meanwhile.',
      'السمع محتاج نت على الموبايل ده. تقدر تكتب دلوقتي.',
    ),
    'error_language_not_supported' || 'error_language_unavailable' => t(
      'This language is not on the phone. Add it in the Google app under Voice.',
      'اللغة دي مش على الموبايل. ضيفها من تطبيق Google، من Voice.',
    ),
    _ => t('Listening stopped. Tap the microphone to try again.', 'السمع وقف. دوس على المايك وجرب تاني.'),
  };

  String _key(int i, Capture item) => '$i ${item is TaskCapture ? item.title : ''}';

  bool _included(String key, Capture item) =>
      (item is TaskCapture && item.aside) == _flipped.contains(key);

  void _save(List<Capture> items) {
    final app = context.read<AppModel>();
    final undo = app.saveCaptures(items);
    unawaited(HapticFeedback.mediumImpact());
    final first = items.first;
    final where = items.length > 1
        ? t('Added ${items.length} things', 'اتضافت ${items.length} حاجات')
        : first is TaskCapture
        ? (first.due == null
              ? t('Added to Tasks, with no date', 'اتضافت في المهام من غير تاريخ')
              : t(
                  'Added: ${relativeDay(parseDay(first.due!), app.now)}',
                  'اتضافت: ${relativeDay(parseDay(first.due!), app.now)}',
                ))
        : t('Added to Money', 'اتضافت في الفلوس');
    say(context, where, undo: undo);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final parsed = parseCaptures(_text.text, app.now, app.prayerClock);
    final items = [
      for (final (i, item) in parsed.indexed)
        (
          key: _key(i, item),
          item: item is TaskCapture && item.ask && _evening.contains(_key(i, item))
              ? item.withTime(eveningOf(item.time!))
              : item,
          ask: item is TaskCapture && item.ask,
        ),
    ];
    final chosen = [for (final i in items) if (_included(i.key, i.item)) i.item];

    return SheetBody(
      title: t("What's on your mind?", 'في بالك إيه؟'),
      trailing: TextButton(
        onPressed: _listening ? null : () => app.set('speakArabic', !app.speakArabic),
        child: Text(app.speakArabic ? t('Listens in Arabic', 'بيسمع عربي') : t('Listens in English', 'بيسمع إنجليزي')),
      ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 10,
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                autofocus: !widget.listen,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                style: context.type.bodyLarge,
                decoration: InputDecoration(
                  hintText: t(
                    'Study after Asr, gym at 7, 120 lunch',
                    'أذاكر بعد العصر، جيم الساعة 7، 120 غدا',
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            _MicButton(listening: _listening, onTap: _listen),
          ],
        ),
        if (_listening || _problem != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 8, start: 4),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _listening ? t('Listening. Say everything at once.', 'سامعك. قول كل حاجة مرة واحدة.') : _problem!,
                style: context.type.bodySmall,
              ),
            ),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              const SizedBox(height: 8),
              for (final i in items)
                _Preview(
                  item: i.item,
                  ask: i.ask,
                  evening: _evening.contains(i.key),
                  included: _included(i.key, i.item),
                  onToggle: () => setState(() => _flipped.contains(i.key) ? _flipped.remove(i.key) : _flipped.add(i.key)),
                  onEvening: (v) => setState(() => v ? _evening.add(i.key) : _evening.remove(i.key)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: chosen.isEmpty ? null : () => _save(chosen),
          child: Text(chosen.length > 1 ? t('Add ${chosen.length}', 'ضيف ${chosen.length}') : t('Add', 'ضيف')),
        ),
      ],
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({required this.listening, required this.onTap});
  final bool listening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: listening ? t('Stop listening', 'وقف السمع') : t('Speak', 'اتكلم'),
    excludeSemantics: true,
    child: Material(
      color: listening ? context.scheme.primary : context.scheme.primaryContainer,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 60,
          child: Icon(
            listening ? Icons.stop_rounded : Icons.mic_rounded,
            size: 28,
            color: listening ? context.scheme.onPrimary : context.scheme.onPrimaryContainer,
          ),
        ),
      ),
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.item,
    required this.ask,
    required this.evening,
    required this.included,
    required this.onToggle,
    required this.onEvening,
  });

  final Capture item;
  final bool ask, evening, included;
  final VoidCallback onToggle;
  final ValueChanged<bool> onEvening;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final (icon, title, detail) = switch (item) {
      TaskCapture i => (
        i.time != null ? Icons.schedule_rounded : Icons.check_circle_outline_rounded,
        i.title,
        [
          if (i.due != null) relativeDay(parseDay(i.due!), app.now) else t('No date', 'من غير تاريخ'),
          if (i.time != null) clockOf(i.time!),
          if (i.nearPrayer != null) _near(i),
          if (i.noPrayerTimes) t('set your city in Spirit to get the hour', 'حدد مدينتك من العبادة عشان نعرف الساعة'),
        ].join(' · '),
      ),
      MoneyCapture i => (
        i.income ? Icons.south_west_rounded : Icons.north_east_rounded,
        i.note.isEmpty ? (i.income ? t('Money in', 'فلوس داخلة') : t('Spending', 'مصروف')) : i.note,
        '${amountText(i.income ? i.amount : -i.amount, sign: i.income)} ${app.currencyName}',
      ),
    };
    return Opacity(
      opacity: included ? 1 : 0.55,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 3, start: 4, end: 14),
              child: Icon(icon, size: 20, color: context.scheme.primary),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.type.titleMedium),
                  Text(detail, style: context.type.bodySmall),
                  if (ask && included) ...[
                    const SizedBox(height: 6),
                    Choices<bool>(
                      options: {false: t('Morning', 'الصبح'), true: t('Evening', 'بالليل')},
                      value: evening,
                      onChanged: onEvening,
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              onPressed: onToggle,
              icon: Icon(included ? Icons.close_rounded : Icons.add_rounded, size: 20),
              tooltip: included ? t('Leave out', 'شيلها') : t('Add this too', 'ضيفها كمان'),
            ),
          ],
        ),
      ),
    );
  }

  static String _near(TaskCapture i) {
    final prayer = prayerLabel(i.nearPrayer!);
    final minutes = i.nearMinutes!;
    if (minutes == 0) return t('at $prayer', 'مع $prayer');
    final gap = durationText(Duration(minutes: minutes.abs()));
    return minutes > 0 ? t('$gap after $prayer', 'بعد $prayer بـ$gap') : t('$gap before $prayer', 'قبل $prayer بـ$gap');
  }
}
