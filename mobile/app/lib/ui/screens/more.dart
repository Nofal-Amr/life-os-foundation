import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_model.dart';
import '../../core/session.dart';
import '../../core/strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'money.dart';
import 'notes.dart';
import 'reminders.dart';
import 'review.dart';
import 'spirit.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          PanelList(
            children: [
              for (final (icon, name, page) in <(IconData, String, Widget)>[
                (Icons.mosque_outlined, t('Spirit', 'العبادة'), const SpiritScreen()),
                (Icons.account_balance_wallet_outlined, t('Money', 'الفلوس'), const MoneyScreen()),
                (Icons.sticky_note_2_outlined, t('Notes', 'النوتس'), const NotesScreen()),
                (Icons.notifications_none_rounded, t('Reminders', 'التذكيرات'), const RemindersScreen()),
                (Icons.edit_note_rounded, t('My day', 'يومي'), const ReviewScreen()),
                (Icons.settings_outlined, t('Settings', 'الإعدادات'), const SettingsScreen()),
              ])
                ListTile(
                  minTileHeight: 58,
                  leading: Icon(icon),
                  title: Text(name),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openPage(context, page),
                ),
            ],
          ),
          SectionTitle(t('On the website for now', 'على الموقع لحد دلوقتي')),
          Panel(
            onTap: () => launchUrl(Uri.parse(website), mode: LaunchMode.externalApplication),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t(
                      'Body, food, gym, study, work, goals and your people are coming here next.',
                      'الجسم والأكل والجيم والمذاكرة والشغل والأهداف وناسك جايين هنا بعد كده.',
                    ),
                    style: context.type.bodyMedium,
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.open_in_new_rounded, size: 18, color: context.life.muted),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _SyncLine(app),
        ],
      ),
    );
  }
}

class _SyncLine extends StatelessWidget {
  const _SyncLine(this.app);
  final AppModel app;

  @override
  Widget build(BuildContext context) {
    final waiting = app.store.pendingCount;
    final sync = app.sync;
    final text = app.auth.demo
        ? t('Sample data. Nothing leaves this phone.', 'بيانات تجربة. مفيش حاجة بتطلع من الموبايل.')
        : sync.running
        ? t('Syncing…', 'بيزامن…')
        : sync.refused.isNotEmpty
        ? t(
            'Kept on this phone, but the server refused: ${sync.refused.keys.join(', ')}.',
            'محفوظ على الموبايل، بس السيرفر رفض: ${sync.refused.keys.join('، ')}.',
          )
        : waiting > 0
        ? t('$waiting changes will be sent when there is internet.', '$waiting تغييرات هتتبعت أول ما ييجي نت.')
        : sync.lastSynced != null
        ? t('Synced at ${clockText(sync.lastSynced!)}', 'آخر مزامنة ${clockText(sync.lastSynced!)}')
        : t('Not synced yet', 'لسه ما اتزامنش');
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: Row(
        children: [
          Expanded(child: Text(text, style: context.type.bodySmall)),
          if (!app.auth.demo)
            TextButton(onPressed: sync.running ? null : sync.run, child: Text(t('Sync now', 'زامن دلوقتي'))),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    context.read<AppModel>().reminders.allowed().then((v) {
      if (mounted) setState(() => _allowed = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    return Scaffold(
      appBar: AppBar(title: Text(t('Settings', 'الإعدادات'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          FieldLabel(t('Language', 'اللغة')),
          Choices<String?>(
            options: {null: t("The phone's", 'لغة الموبايل'), 'ar': 'عربي', 'en': 'English'},
            value: app.language,
            onChanged: (v) => app.set('language', v),
          ),
          FieldLabel(t('Look', 'الشكل')),
          Choices<String>(
            options: {
              'system': t("The phone's", 'زي الموبايل'),
              'light': t('Light', 'فاتح'),
              'dark': t('Dark', 'غامق'),
            },
            value: app.themeChoice,
            onChanged: (v) => app.set('theme', v),
          ),
          SectionTitle(t('Reminders', 'التذكيرات')),
          Panel(
            child: Column(
              children: [
                if (_allowed == false)
                  ListTile(
                    title: Text(t('Reminders are blocked on this phone', 'التذكيرات مقفولة على الموبايل')),
                    trailing: TextButton(
                      onPressed: () async {
                        final v = await app.reminders.ask();
                        if (mounted) setState(() => _allowed = v);
                      },
                      child: Text(t('Allow', 'اسمح')),
                    ),
                  ),
                SwitchListTile(
                  title: Text(t('Prayer times', 'مواقيت الصلاة')),
                  value: app.prayerNotices,
                  onChanged: (v) => app.set('prayerNotices', v),
                ),
                if (app.prayerNotices)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Choices<int>(
                        options: {
                          0: t('At the time only', 'في الوقت بس'),
                          10: t('Also 10 min before', 'وقبلها بـ 10 دقايق'),
                          20: t('Also 20 min before', 'وقبلها بـ 20 دقيقة'),
                        },
                        value: app.prayerLead,
                        onChanged: (v) => app.set('prayerLead', v),
                      ),
                    ),
                  ),
                const Divider(),
                ListTile(
                  title: Text(t('Test a reminder', 'جرب تذكير')),
                  subtitle: Text(
                    t(
                      'Rings in 10 seconds. Lock the phone and wait.',
                      'هيرن بعد 10 ثواني. اقفل الموبايل واستنى.',
                    ),
                    style: context.type.bodySmall,
                  ),
                  onTap: () async {
                    await app.reminders.ask();
                    await app.reminders.test();
                    if (context.mounted) say(context, t('Coming in 10 seconds', 'جاي بعد 10 ثواني'));
                  },
                ),
              ],
            ),
          ),
          SectionTitle(t('Account', 'الحساب')),
          Panel(
            child: ListTile(
              title: Text(app.auth.demo ? t('Trying it with sample data', 'بتجرب ببيانات تجربة') : app.auth.session?.email ?? ''),
              trailing: TextButton(
                onPressed: () => _leave(context, app),
                child: Text(app.auth.demo ? t('Finish trying', 'خلصت تجربة') : t('Sign out', 'اخرج')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _leave(BuildContext context, AppModel app) async {
    if (!app.auth.demo) {
      await app.sync.run(pull: false);
      final waiting = app.store.pendingCount;
      if (!context.mounted) return;
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('Sign out?', 'تخرج؟')),
          content: Text(
            waiting == 0
                ? t(
                    'Everything is saved in your account. This phone keeps no copy.',
                    'كل حاجة محفوظة في حسابك. الموبايل مش هيفضل عليه نسخة.',
                  )
                : t(
                    '$waiting changes have not been sent yet and would be lost.',
                    '$waiting تغييرات لسه ما اتبعتتش، وهتضيع لو خرجت.',
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Stay', 'خليني'))),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(waiting == 0 ? t('Sign out', 'اخرج') : t('Sign out and lose them', 'اخرج وضيّعهم')),
            ),
          ],
        ),
      );
      if (sure != true || !context.mounted) return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    await app.auth.signOut();
  }
}
