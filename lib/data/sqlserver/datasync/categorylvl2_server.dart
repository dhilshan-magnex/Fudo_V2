import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../api/api_http_client.dart';

class CategoryLvl2Api {
  CategoryLvl2Api({http.Client? client, String? baseUrl})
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


  Future<Map<String, dynamic>> getCategory({
    required String catCode,
    required String catLv2Code,
  }) async {
    _validateRequired(catCode, 'Cat_Code');
    _validateRequired(catLv2Code, 'Cat_Lv2_Code');
    final response = await _client.get(
      await _uri(catLv2Code: catLv2Code, catCode: catCode),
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
    required String catLv2Code,
    required String catLv2Name,
    int? displayOrderId,
  }) async {
    _validateRequired(catCode, 'Cat_Code');
    _validateRequired(catLv2Code, 'Cat_Lv2_Code');
    _validateRequired(catLv2Name, 'Cat_Lv2_Name');
    final response = await _client.post(
      await _uri(),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Cat_Code': catCode,
        'Cat_Lv2_Code': catLv2Code,
        'Cat_Lv2_Name': catLv2Name,
        'Display_Order_ID': ?displayOrderId,
      }),
    );
    _dataFromResponse(response, 'Create category', allowEmpty: true);
  }

  void _validateRequired(String value, String field) {
    if (value.trim().isEmpty) throw ArgumentError('$field is required.');
  }

  Future<Uri> _uri({String? catLv2Code, String? catCode}) async {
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
      pathSegments: [...segments, 'api', 'category-lvl2', ?catLv2Code],
      queryParameters: {...base.queryParameters, 'Cat_Code': ?catCode},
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
