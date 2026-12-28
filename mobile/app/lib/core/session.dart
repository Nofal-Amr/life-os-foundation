import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// The same public address and publishable key the website uses
/// (src/integrations/supabase/client.ts). Item-level security limits every
/// request to the signed-in person's own rows.
const supabaseUrl = 'https://albrfuugjiimogrtepql.supabase.co';
const supabaseKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFsYnJmdXVnamlpbW9ncnRlcHFsIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk5MTc4MzQsImV4cCI6MjEwNTQ5MzgzNH0.hY9AWbqujyZ0fY_uL3TfvtMsEH3jlNcK0RrXIeBIgZQ';
const website = 'https://lifeos0.vercel.app';

/// The website hands a finished browser sign-in back through this address.
const callbackScheme = 'lifeosnative';

class Session {
  Session({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    this.email,
  });

  final String accessToken, refreshToken, userId;

  /// Seconds since 1970.
  final int expiresAt;
  final String? email;

  Map<String, dynamic> toJson() => {
    'access': accessToken,
    'refresh': refreshToken,
    'expires': expiresAt,
    'user': userId,
    'email': email,
  };

  static Session fromJson(Map<String, dynamic> j) => Session(
    accessToken: j['access'] as String,
    refreshToken: j['refresh'] as String,
    expiresAt: j['expires'] as int,
    userId: j['user'] as String,
    email: j['email'] as String?,
  );

  static Session fromToken(Map<String, dynamic> j) {
    final user = j['user'] as Map<String, dynamic>;
    return Session(
      accessToken: j['access_token'] as String,
      refreshToken: j['refresh_token'] as String,
      expiresAt: (j['expires_at'] as num?)?.toInt() ?? _now() + ((j['expires_in'] as num?) ?? 3600).toInt(),
      userId: user['id'] as String,
      email: user['email'] as String?,
    );
  }

  /// lifeosnative://auth-callback#access_token=…&refresh_token=…: who it is comes
  /// from the token's own claims.
  static Session? fromCallback(Uri uri) {
    if (uri.scheme != callbackScheme || uri.host != 'auth-callback') return null;
    try {
      final p = Uri.splitQueryString(uri.fragment);
      final access = p['access_token']!;
      final claims =
          jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(access.split('.')[1]))))
              as Map<String, dynamic>;
      return Session(
        accessToken: access,
        refreshToken: p['refresh_token']!,
        expiresAt: (claims['exp'] as num).toInt(),
        userId: claims['sub'] as String,
        email: claims['email'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

class SignInFailed implements Exception {
  const SignInFailed(this.code);

  /// "invalid_credentials", "offline", or what the server said.
  final String code;
}

/// Who is signed in. Kept in the phone's encrypted storage. Being offline never
/// signs anyone out; only the server turning the refresh token down does.
class Auth extends ChangeNotifier {
  Auth({http.Client? client, this._storage = const FlutterSecureStorage()})
    : _client = client ?? http.Client();

  final http.Client _client;
  final FlutterSecureStorage _storage;
  static const _key = 'session';
  static const _pending = 'signInStartedAt';

  Session? session;
  bool demo = false;
  bool get signedIn => demo || session != null;

  /// Set when the server ended the session, so the sign-in page can say why.
  bool expired = false;
  Future<Session?>? _refreshing;

  Future<void> load() async {
    demo = (await SharedPreferences.getInstance()).getBool('demo') ?? false;
    try {
      final saved = await _storage.read(key: _key);
      if (saved != null) session = Session.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } catch (_) {
      // Unreadable after a phone transfer: sign in again.
      await _storage.delete(key: _key);
    }
  }

  Future<void> _save(Session? value) async {
    session = value;
    if (value == null) {
      await _storage.delete(key: _key);
    } else {
      expired = false;
      await _storage.write(key: _key, value: jsonEncode(value.toJson()));
    }
    notifyListeners();
  }

  Future<Session> _token(String grant, Map<String, String> body) async {
    final http.Response r;
    try {
      r = await _client
          .post(
            Uri.parse('$supabaseUrl/auth/v1/token?grant_type=$grant'),
            headers: {'apikey': supabaseKey, 'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const SignInFailed('offline');
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      throw SignInFailed('server ${r.statusCode}');
    }
    if (r.statusCode != 200) {
      // A busy or failing server isn't a refusal, so it must not sign anyone out.
      if (r.statusCode >= 500 || r.statusCode == 429) throw SignInFailed('server ${r.statusCode}');
      final m = json as Map<String, dynamic>;
      throw SignInFailed('refused:${m['error_code'] ?? m['error_description'] ?? m['msg'] ?? r.statusCode}');
    }
    return Session.fromToken(json as Map<String, dynamic>);
  }

  Future<void> signIn(String email, String password) async =>
      _save(await _token('password', {'email': email.trim(), 'password': password}));

  /// Google (or a new account) goes through the website in the browser, which
  /// hands the session back. Any page could open that address, so a result only
  /// counts for half an hour after this app asked for one, and only once.
  Future<void> signInWithBrowser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_pending, _now());
    await launchUrl(Uri.parse('$website/auth?handoff=native'), mode: LaunchMode.externalApplication);
  }

  Future<bool> finishBrowserSignIn(Uri uri) async {
    if (uri.scheme != callbackScheme) return false;
    final prefs = await SharedPreferences.getInstance();
    final started = prefs.getInt(_pending) ?? 0;
    await prefs.remove(_pending);
    if (started == 0 || _now() - started > 30 * 60 || _now() < started) return false;
    final next = Session.fromCallback(uri);
    if (next == null) return false;
    await _save(next);
    return true;
  }

  /// A token the server accepts, refreshed shortly before it runs out.
  /// Null when signed out; throws [SocketException] when offline.
  Future<String?> token({bool force = false}) async {
    final s = session;
    if (s == null) return null;
    if (!force && s.expiresAt - 60 > _now()) return s.accessToken;
    return (await (_refreshing ??= _refresh(s).whenComplete(() => _refreshing = null)))?.accessToken;
  }

  Future<Session?> _refresh(Session s) async {
    try {
      final next = await _token('refresh_token', {'refresh_token': s.refreshToken});
      await _save(next);
      return next;
    } on SignInFailed catch (e) {
      if (!e.code.startsWith('refused:')) throw const SocketException('offline');
      expired = true;
      await _save(null);
      return null;
    }
  }

  Future<void> startDemo() async {
    demo = true;
    await (await SharedPreferences.getInstance()).setBool('demo', true);
    notifyListeners();
  }

  Future<void> signOut() async {
    demo = false;
    await (await SharedPreferences.getInstance()).setBool('demo', false);
    await _save(null);
  }
}
