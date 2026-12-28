import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/dates.dart';
import '../theme.dart';
import '../widgets.dart';

String _kind(String k) => switch (k) {
  'wins' => t('Good', 'حاجة حلوة'),
  'challenges' => t('Hard', 'حاجة صعبة'),
  'gratitude' => t('Grateful for', 'الحمد لله على'),
  _ => t('Idea', 'فكرة'),
};

/// One line at a time; the lines become the day's review.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _text = TextEditingController();
  String _as = 'wins';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final reviews = app.store.all('daily_reviews').where(_hasLines).toList()
      ..sort((a, b) => '${b['review_date']}'.compareTo('${a['review_date']}'));
    return Scaffold(
      appBar: AppBar(title: Text(t('My day', 'يومي'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Choices<String>(
            options: {for (final k in ['wins', 'challenges', 'gratitude', 'idea']) k: _kind(k)},
            value: _as,
            onChanged: (v) => setState(() => _as = v),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            minLines: 1,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: t('One line is enough', 'سطر واحد كفاية')),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _text.text.trim().isEmpty
                ? null
                : () {
                    // One reflection is one line, so a pasted paragraph stays together.
                    app.addReflection(_as, _text.text.replaceAll(RegExp(r'\s*\n\s*'), ' '));
                    HapticFeedback.mediumImpact();
                    if (_as == 'idea') say(context, t('Kept in Notes', 'اتحفظت في النوتس'));
                    setState(_text.clear);
                  },
            child: Text(t('Keep it', 'احفظها')),
          ),
          for (final r in reviews.take(60)) ...[
            SectionTitle(relativeDay(parseDay(r.day('review_date')!), app.now)),
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final k in ['wins', 'challenges', 'gratitude'])
                    if ((r.text(k) ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(_kind(k), style: context.type.bodySmall),
                      Text(r.text(k)!.trim()),
                    ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static bool _hasLines(Item r) =>
      ['wins', 'challenges', 'gratitude'].any((k) => (r.text(k) ?? '').trim().isNotEmpty);
}
