import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Клиент для API магазина (server/server.js веб-проекта).
class Api {
  static String? _token;

  static Future<void> loadToken() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString('token');
  }

  static bool get isLoggedIn => _token != null;

  static Future<void> logout() async {
    _token = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('token');
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  static dynamic _handle(http.Response r) {
    final body = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    final msg = (body is Map && body['error'] != null) ? body['error'] : 'Ошибка ${r.statusCode}';
    // токен просрочен — выходим, чтобы пользователь вошёл заново
    if (r.statusCode == 401 && _token != null) logout();
    throw ApiException(msg.toString());
  }

  static Future<dynamic> _call(Future<http.Response> Function() f) async {
    try {
      return _handle(await f().timeout(const Duration(seconds: 10)));
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Нет связи с сервером ($apiBase). Запущен ли сайт (npm start)?');
    }
  }

  // ---------- вход ----------
  static Future<void> login(String email, String password) async {
    final data = await _call(() => http.post(Uri.parse('$apiBase/auth/login'),
        headers: _headers, body: jsonEncode({'email': email, 'password': password})));
    if (data['user']['role'] != 'seller') {
      throw ApiException('Это приложение только для продавцов');
    }
    _token = data['token'];
    final p = await SharedPreferences.getInstance();
    await p.setString('token', _token!);
  }

  // ---------- товары ----------
  static Future<List<dynamic>> products() async =>
      await _call(() => http.get(Uri.parse('$apiBase/seller/products'), headers: _headers));

  /// id == null -> создать, иначе изменить. imageUrl передаём как есть, чтобы PUT не стирал картинку.
  static Future<void> saveProduct({
    int? id,
    required String title,
    required String description,
    required String price,
    required String stock,
    required String category,
    String imageUrl = '',
  }) async {
    final body = jsonEncode({
      'title': title,
      'description': description,
      'price': price,
      'stock': stock,
      'category': category,
      'image_url': imageUrl,
    });
    await _call(() => id == null
        ? http.post(Uri.parse('$apiBase/products'), headers: _headers, body: body)
        : http.put(Uri.parse('$apiBase/products/$id'), headers: _headers, body: body));
  }

  /// true, если товар уже был в заказах и сервер просто скрыл его (остаток 0).
  static Future<bool> deleteProduct(int id) async {
    final data = await _call(() => http.delete(Uri.parse('$apiBase/products/$id'), headers: _headers));
    return data is Map && data['hidden'] == true;
  }

  // ---------- заказы ----------
  static Future<List<dynamic>> orders() async =>
      await _call(() => http.get(Uri.parse('$apiBase/seller/orders'), headers: _headers));

  static Future<void> setOrderStatus(int id, String status) async {
    await _call(() => http.patch(Uri.parse('$apiBase/orders/$id/status'),
        headers: _headers, body: jsonEncode({'status': status})));
  }
}
