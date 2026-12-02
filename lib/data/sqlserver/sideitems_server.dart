import '../../core/config/server_settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/api_http_client.dart';

/// Talks to the Node.js API for SQL table dbo.Side_Items.
///
///   GET  /api/side-items                           -> all side items
///   GET  /api/side-items/:Menu_ID/:Side_Menu_ID    -> one (e.g. /api/side-items/SODA01/CHIPS01)
///   POST /api/side-items                           -> create a side item
class SideItemsServerApi {
  SideItemsServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getSideItems() async {
    final response = await _client.get(
      await _uri(['side-items']),
      headers: const {'Accept': 'application/json'},
    );
    return _rowsFromResponse(response, 'Get side items');
  }

  /// Returns the side item, or `null` when the server answers 404.
  Future<Map<String, dynamic>?> getSideItem(
    String menuId,
    String sideMenuId,
  ) async {
    _validateKeys(menuId, sideMenuId);
    final response = await _client.get(
      await _uri(['side-items', menuId.trim(), sideMenuId.trim()]),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;

    final payload = _payloadFromResponse(response, 'Get side item');
    final data = payload['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) {
      if (data.isEmpty) return null;
      if (data.first is Map) return Map<String, dynamic>.from(data.first);
    }
    throw const FormatException('Get side item returned invalid data.');
  }

  Future<void> createSideItem({
    required String menuId,
    required String sideMenuId,
    num? sideMenuPrice,
    num? deliveryPrice,
    num? takeAwayPrice,
    int? sideMenuGroup,
  }) async {
    _validateKeys(menuId, sideMenuId);
    _validateNumber(sideMenuPrice, 'Side_Menu_Price');
    _validateNumber(deliveryPrice, 'Delivery_Price');
    _validateNumber(takeAwayPrice, 'TakeAway_Price');

    final response = await _client.post(
      await _uri(['side-items']),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Menu_ID': menuId.trim(),
        'Side_Menu_ID': sideMenuId.trim(),
        // decimal(14,3): sent as strings like "1.500", as in the API example.
        'Side_Menu_Price': ?sideMenuPrice?.toStringAsFixed(3),
        'Delivery_Price': ?deliveryPrice?.toStringAsFixed(3),
        'TakeAway_Price': ?takeAwayPrice?.toStringAsFixed(3),
        'Side_Menu_Group': ?sideMenuGroup,
      }),
    );
    _payloadFromResponse(response, 'Create side item');
  }

  void _validateKeys(String menuId, String sideMenuId) {
    _validateRequired(menuId, 'Menu_ID', 20);
    _validateRequired(sideMenuId, 'Side_Menu_ID', 20);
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

  void _validateNumber(num? value, String field) {
    if (value != null && !value.isFinite) {
      throw ArgumentError('$field must be a finite number.');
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
