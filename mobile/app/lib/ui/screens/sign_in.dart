import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/session.dart';
import '../../core/strings.dart';
import '../theme.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _show = false;
  String? _problem;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await work();
    } on SignInFailed catch (e) {
      _problem = switch (e.code) {
        'offline' => t('No internet. Signing in needs it once.', 'مفيش نت. الدخول محتاجه مرة واحدة بس.'),
        'refused:invalid_credentials' => t('That email and password don\'t match.', 'الإيميل أو الباسورد مش مظبوط.'),
        'refused:email_not_confirmed' => t('Open the link in your email first.', 'افتح اللينك اللي في الإيميل الأول.'),
        _ => t('Signing in didn\'t work. Try again in a minute.', 'الدخول مانفعش. جرب تاني بعد دقيقة.'),
      };
    } catch (_) {
      _problem = t('That didn\'t work. Try again.', 'مانفعش. جرب تاني.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final ready = _email.text.contains('@') && _password.text.isNotEmpty && !_busy;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () => app.set('language', arabic ? 'en' : 'ar'),
                      child: Text(arabic ? 'English' : 'عربي'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(t('Say it. Life OS keeps it.', 'قولها، وLife OS يشيلها عنك.'), style: context.type.displaySmall),
                  const SizedBox(height: 10),
                  Text(
                    t(
                      'Your tasks, your day, your prayers and your money in one calm place.',
                      'مهامك ويومك وصلاتك وفلوسك في مكان واحد هادي.',
                    ),
                    style: context.type.bodyLarge!.copyWith(color: context.life.muted),
                  ),
                  const SizedBox(height: 32),
                  if (app.auth.expired)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        t(
                          'Please sign in again. What you added on this phone is still here.',
                          'ادخل تاني من فضلك. اللي ضفته على الموبايل لسه موجود.',
                        ),
                      ),
                    ),
                  AutofillGroup(
                    child: Column(
                      children: [
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textDirection: TextDirection.ltr,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(labelText: t('Email', 'الإيميل')),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _password,
                          obscureText: !_show,
                          autofillHints: const [AutofillHints.password],
                          textDirection: TextDirection.ltr,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => ready ? _run(() => app.auth.signIn(_email.text, _password.text)) : null,
                          decoration: InputDecoration(
                            labelText: t('Password', 'الباسورد'),
                            suffixIcon: IconButton(
                              icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                              tooltip: _show ? t('Hide password', 'اخفي الباسورد') : t('Show password', 'اظهر الباسورد'),
                              onPressed: () => setState(() => _show = !_show),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_problem != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Semantics(liveRegion: true, child: Text(_problem!)),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: ready ? () => _run(() => app.auth.signIn(_email.text, _password.text)) : null,
                    child: Text(_busy ? t('Signing in…', 'بندخل…') : t('Sign in', 'ادخل')),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _run(app.auth.signInWithBrowser),
                    child: Text(t('Google or a new account', 'جوجل أو حساب جديد')),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _busy ? null : () => _run(app.startDemo),
                    child: Text(t('Try it first, no account', 'جربه الأول من غير حساب')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
