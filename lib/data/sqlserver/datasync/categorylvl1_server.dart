import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../api/api_http_client.dart';

class CategoryLvl1Api {
  CategoryLvl1Api({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getCategories() async {
    final response = await _client.get(
      await _uri(),
      headers: const {'Accept': 'application/json'},
    );
    final data = _dataFromResponse(response, 'Get categories');
    if (data is! List || data.any((row) => row is! Map)) {
      throw FormatException('Get categories returned invalid data.');
    }
    return data.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<Map<String, dynamic>> getCategory(String catCode) async {
    _validateRequired(catCode, 'Cat_Code');
    final response = await _client.get(
      await _uri(catCode),
      headers: const {'Accept': 'application/json'},
    );
    final data = _dataFromResponse(response, 'Get category');
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List && data.length == 1 && data.first is Map) {
      return Map<String, dynamic>.from(data.first as Map);
    }
    throw FormatException('Get category returned invalid data.');
  }

  Future<void> createCategory({
    required String catCode,
    required String catName,
    String? catType,
    String? colorCode,
    String? catImage,
    int? displayOrderId,
    int? dine,
    int? delivery,
    int? takeAway,
  }) async {
    _validateRequired(catCode, 'Cat_Code');
    _validateRequired(catName, 'Cat_Name');
    final response = await _client.post(
      await _uri(),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Cat_Code': catCode,
        'Cat_Name': catName,
        'Cat_Type': ?catType,
        'Color_Code': ?colorCode,
        'Cat_Image': ?catImage,
        'Display_Order_ID': ?displayOrderId,
        'Dine': ?dine,
        'Delivery': ?delivery,
        'TakeAway': ?takeAway,
      }),
    );
    _dataFromResponse(response, 'Create category', allowEmpty: true);
  }

  void _validateRequired(String value, String field) {
    if (value.trim().isEmpty) throw ArgumentError('$field is required.');
  }

  Future<Uri> _uri([String? catCode]) async {
    final baseUrl = _baseUrl.isNotEmpty
        ? _baseUrl
        : (await ServerSettings.getBaseUrl() ?? '').trim();
    if (baseUrl.isEmpty) {
      throw StateError('Enter the Node.js API server address in device setup.');
    }
    final base = Uri.parse(baseUrl);
    final segments = base.pathSegments.toList();
    while (segments.isNotEmpty && segments.last.isEmpty) {
      segments.removeLast();
    }
    return base.replace(
      pathSegments: [...segments, 'api', 'category-lvl1', ?catCode],
    );
  }

  dynamic _dataFromResponse(
    http.Response response,
    String operation, {
    bool allowEmpty = false,
  }) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = '';
      try {
        final body = jsonDecode(response.body);
        if (body is Map) {
          final message = body['message'] ?? body['error'];
          if (message is String) detail = message;
        }
      } on FormatException {
        // HTML or empty error responses have no API message to display.
      }
      throw Exception(
        '$operation failed (HTTP ${response.statusCode})'
        '${detail.isEmpty ? '.' : ': $detail'}',
      );
    }
    if (allowEmpty && response.body.trim().isEmpty) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is Map && decoded['success'] == false) {
      throw Exception(
        '$operation failed: ${decoded['message'] ?? decoded['error'] ?? 'unknown error'}',
      );
    }
    return decoded is Map && decoded.containsKey('data')
        ? decoded['data']
        : decoded;
  }
}
