import '../../core/config/server_settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/api_http_client.dart';


class DiscountMastServerApi {
  DiscountMastServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getDiscounts() async {
    final response = await _client.get(
      await _uri(['discounts']),
      headers: const {'Accept': 'application/json'},
    );
    return _rowsFromResponse(response, 'Get discounts');
  }

  /// Returns the discount, or `null` when the server answers 404.
  Future<Map<String, dynamic>?> getDiscount(String discountCode) async {
    _validateDiscountCode(discountCode);
    final response = await _client.get(
      await _uri(['discounts', discountCode.trim()]),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;

    final payload = _payloadFromResponse(response, 'Get discount');
    final data = payload['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) {
      if (data.isEmpty) return null;
      if (data.first is Map) return Map<String, dynamic>.from(data.first);
    }
    throw const FormatException('Get discount returned invalid data.');
  }

  Future<void> createDiscount({
    required String discountCode,
    String? discountName,
    num? discountRate,
    String? userGroupCode,
    String? catType,
  }) async {
    _validateDiscountCode(discountCode);
    _validateLength(discountName, 'Discount_Name', 20);
    _validateLength(userGroupCode, 'User_Group_Code', 10);
    _validateLength(catType, 'Cat_Type', 50);
    if (discountRate != null && !discountRate.isFinite) {
      throw ArgumentError('Discount_Rate must be a finite number.');
    }

    final response = await _client.post(
      await _uri(['discounts']),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Discount_Code': discountCode.trim(),
        'Discount_Name': ?discountName,
        'Discount_Rate': ?discountRate?.toStringAsFixed(3),
        'User_Group_Code': ?userGroupCode,
        'Cat_Type': ?catType,
      }),
    );
    _payloadFromResponse(response, 'Create discount');
  }

  void _validateDiscountCode(String discountCode) {
    if (discountCode.trim().isEmpty) {
      throw ArgumentError('Discount_Code is required.');
    }
    _validateLength(discountCode.trim(), 'Discount_Code', 20);
  }

  void _validateLength(String? value, String field, int maxLength) {
    if (value != null && value.length > maxLength) {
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
