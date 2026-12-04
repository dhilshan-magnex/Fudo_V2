import '../../core/config/server_settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/api_http_client.dart';

class TaxMasterServerApi {
  TaxMasterServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getTaxMasters() async {
    final response = await _client.get(
      await _uri(['tax-master']),
      headers: const {'Accept': 'application/json'},
    );
    return _rowsFromResponse(response, 'Get tax masters');
  }

  /// Returns the tax master, or `null` when the server answers 404.
  Future<Map<String, dynamic>?> getTaxMaster(String taxCode) async {
    _validateTaxCode(taxCode);
    final response = await _client.get(
      await _uri(['tax-master', taxCode.trim()]),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;

    final payload = _payloadFromResponse(response, 'Get tax master');
    final data = payload['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) {
      if (data.isEmpty) return null;
      if (data.first is Map) return Map<String, dynamic>.from(data.first);
    }
    throw const FormatException('Get tax master returned invalid data.');
  }

  Future<void> createTaxMaster({
    required String taxCode,
    String? taxName,
    num? taxRate,
    String? formula,
  }) async {
    _validateTaxCode(taxCode);
    _validateLength(taxName, 'Tax_Name', 20);
    _validateLength(formula, 'Formula', 100);
    if (taxRate != null && !taxRate.isFinite) {
      throw ArgumentError('Tax_Rate must be a finite number.');
    }

    final response = await _client.post(
      await _uri(['tax-master']),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Tax_Code': taxCode.trim(),
        'Tax_Name': taxName,
        // decimal(14,3): sent as a string like "8.000", as in the API example.
        'Tax_Rate': taxRate?.toStringAsFixed(3),
        'Formula': formula,
      }),
    );
    _payloadFromResponse(response, 'Create tax master');
  }

  void _validateTaxCode(String taxCode) {
    final trimmed = taxCode.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Tax_Code is required.');
    }
    if (trimmed.length > 5) {
      throw ArgumentError('Tax_Code must be at most 5 characters.');
    }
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
