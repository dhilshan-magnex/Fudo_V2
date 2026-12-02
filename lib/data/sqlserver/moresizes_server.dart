import '../../core/config/server_settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/api_http_client.dart';


class MoreSizesServerApi {
  MoreSizesServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getMoreSizes() async {
    final response = await _client.get(
      await _uri(['more-sizes']),
      headers: const {'Accept': 'application/json'},
    );
    return _rowsFromResponse(response, 'Get more sizes');
  }

  Future<Map<String, dynamic>?> getMoreSize(
    String menuId,
    String msMenuId,
  ) async {
    _validateKeys(menuId, msMenuId);
    final response = await _client.get(
      await _uri(['more-sizes', menuId.trim(), msMenuId.trim()]),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;

    final payload = _payloadFromResponse(response, 'Get more size');
    final data = payload['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) {
      if (data.isEmpty) return null;
      if (data.first is Map) return Map<String, dynamic>.from(data.first);
    }
    throw const FormatException('Get more size returned invalid data.');
  }

  Future<void> createMoreSize({
    required String menuId,
    required String msMenuId,
  }) async {
    _validateKeys(menuId, msMenuId);

    final response = await _client.post(
      await _uri(['more-sizes']),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Menu_ID': menuId.trim(),
        'MS_Menu_ID': msMenuId.trim(),
      }),
    );
    _payloadFromResponse(response, 'Create more size');
  }

  void _validateKeys(String menuId, String msMenuId) {
    _validateRequired(menuId, 'Menu_ID', 20);
    _validateRequired(msMenuId, 'MS_Menu_ID', 20);
  }

  void _validateRequired(String value, String field, int maxLength) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('$field is required.');
    }
    if (trimmed.length > maxLength) {
      throw ArgumentError('$field must be at most $maxLength characters.');
    }
  }

  Future<Uri> _uri(List<String> segments) async {
    final baseUrl = _baseUrl.isNotEmpty
        ? _baseUrl
        : (await ServerSettings.getBaseUrl() ?? '').trim();
    if (baseUrl.isEmpty) {
      throw StateError('Enter the Node.js API server address in device setup.');
    }
    final base = Uri.parse(baseUrl);
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        'api',
        ...segments,
      ],
    );
  }

  List<Map<String, dynamic>> _rowsFromResponse(
    http.Response response,
    String operation,
  ) {
    final payload = _payloadFromResponse(response, operation);
    final data = payload['data'];
    if (data is! List || data.any((row) => row is! Map)) {
      throw FormatException('$operation returned invalid data.');
    }
    return data.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Map<String, dynamic> _payloadFromResponse(
    http.Response response,
    String operation,
  ) {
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
        '${detail.isEmpty ? '.' : ': $detail'}'
        '${response.request == null ? '' : '\nURL: ${response.request!.url}'}',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw FormatException('$operation returned an invalid response.');
    }
    if (decoded['success'] == false) {
      throw Exception(
        '$operation failed: ${decoded['message'] ?? 'unknown error'}',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }
}
