import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/order.dart';
import '../models/product.dart';
import '../models/seller_user.dart';

/// Error with a message that can be shown to the user as is.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// The only class that talks to the Express server (shop/server/server.js).
/// Screens and cubits never see URLs, headers or JSON.
class SellerRepository {
  SellerRepository({required String baseUrl, http.Client? client})
    : _baseUrl = baseUrl,
      _client = client ?? http.Client();

  final http.Client _client;
  String _baseUrl;
  String? _token;

  /// Called when the server answers 401 (token expired or the account was
  /// blocked by the admin) -> AuthCubit logs out and shows the reason.
  void Function(String message)? onUnauthorized;

  static const _timeout = Duration(seconds: 12);
  static const _uploadTimeout = Duration(seconds: 40);

  String get baseUrl => _baseUrl;
  set baseUrl(String value) => _baseUrl = value;
  set token(String? value) => _token = value;

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  // ---------------- low level ----------------

  Future<dynamic> _send(
    Future<http.Response> Function() request, {
    Duration timeout = _timeout,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        'The server is not answering. Check the server address in settings.',
      );
    } catch (_) {
      throw ApiException(
        'No connection to the server ($_baseUrl). '
        'Is the laptop server running and the phone on the same network?',
      );
    }
    return _decode(response);
  }

  dynamic _decode(http.Response response) {
    dynamic body;
    if (response.bodyBytes.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        body = null;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;

    final message = body is Map && body['error'] is String
        ? body['error'] as String
        : 'Server error (${response.statusCode})';
    if (response.statusCode == 401 && _token != null) {
      onUnauthorized?.call(message);
    }
    throw ApiException(message, statusCode: response.statusCode);
  }

  Map<String, dynamic> _asMap(dynamic data) =>
      data is Map<String, dynamic> ? data : const {};

  List<Map<String, dynamic>> _asList(dynamic data) =>
      data is List ? data.whereType<Map<String, dynamic>>().toList() : const [];

  // ---------------- auth ----------------

  Future<Session> login(String email, String password) async {
    final data = await _send(
      () => _client.post(
        _uri('/auth/login'),
        headers: _headers,
        body: jsonEncode({'email': email.trim(), 'password': password}),
      ),
    );
    return Session.fromJson(_asMap(data));
  }

  Future<Session> registerSeller({
    required String name,
    required String email,
    required String password,
  }) async {
    final data = await _send(
      () => _client.post(
        _uri('/auth/register'),
        headers: _headers,
        body: jsonEncode({
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'role': 'seller',
        }),
      ),
    );
    return Session.fromJson(_asMap(data));
  }

  /// Cheap public request used by "Test connection".
  Future<void> ping() async {
    await _send(() => _client.get(_uri('/categories'), headers: _headers));
  }

  // ---------------- products ----------------

  Future<List<Product>> fetchMyProducts() async {
    final data = await _send(
      () => _client.get(_uri('/seller/products'), headers: _headers),
    );
    return _asList(data).map(Product.fromJson).toList();
  }

  Future<Product> createProduct(ProductInput input) async {
    final data = await _send(
      () => _client.post(
        _uri('/products'),
        headers: _headers,
        body: jsonEncode(input.toJson()),
      ),
    );
    return Product.fromJson(_asMap(data));
  }

  Future<Product> updateProduct(int id, ProductInput input) async {
    final data = await _send(
      () => _client.put(
        _uri('/products/$id'),
        headers: _headers,
        body: jsonEncode(input.toJson()),
      ),
    );
    return Product.fromJson(_asMap(data));
  }

  /// Returns true if the server only HID the product (it is already in
  /// orders, so it can't be deleted - stock becomes 0 instead).
  Future<bool> deleteProduct(int id) async {
    final data = await _send(
      () => _client.delete(_uri('/products/$id'), headers: _headers),
    );
    return _asMap(data)['hidden'] == true;
  }

  /// Uploads a photo (multipart/form-data, field "image").
  /// Returns the path to store in image_url, e.g. "/uploads/123.jpg".
  Future<String> uploadImage(File file) async {
    final data = await _send(() async {
      final request = http.MultipartRequest('POST', _uri('/upload'));
      if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
      request.files.add(await http.MultipartFile.fromPath('image', file.path));
      final streamed = await _client.send(request);
      return http.Response.fromStream(streamed);
    }, timeout: _uploadTimeout);
    final url = _asMap(data)['url'];
    if (url is! String || url.isEmpty) {
      throw const ApiException('The server did not return the photo address');
    }
    return url;
  }

  // ---------------- orders ----------------

  Future<List<Order>> fetchOrders() async {
    final data = await _send(
      () => _client.get(_uri('/seller/orders'), headers: _headers),
    );
    return _asList(data).map(Order.fromJson).toList();
  }

  Future<void> updateOrderStatus(int orderId, OrderStatus status) async {
    await _send(
      () => _client.patch(
        _uri('/orders/$orderId/status'),
        headers: _headers,
        body: jsonEncode({'status': status.apiValue}),
      ),
    );
  }
}
