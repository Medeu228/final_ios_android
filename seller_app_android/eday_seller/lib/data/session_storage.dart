import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/seller_user.dart';

/// Keeps the JWT session on the phone, so the app opens already logged in.
/// (For a real product the token would go to Android KeyStore via
/// flutter_secure_storage - SharedPreferences is not encrypted.)
class SessionStorage {
  SessionStorage(this._prefs);

  final SharedPreferences _prefs;
  static const _key = 'seller_session';

  Session? load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final session = Session.fromJson(json);
      return session.token.isEmpty || !session.user.isSeller ? null : session;
    } on FormatException {
      return null;
    }
  }

  Future<void> save(Session session) =>
      _prefs.setString(_key, jsonEncode(session.toJson()));

  Future<void> clear() => _prefs.remove(_key);
}
