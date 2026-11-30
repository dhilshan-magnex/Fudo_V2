import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../api/api_http_client.dart';
import 'updflag_server.dart';

// API client for Quick Service bills (`Ref_Type == QS`).
class QuickServiceApi {
  QuickServiceApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  /// POST /api/bills – saves a Quick Service bill with payment.
  Future<dynamic> createBill({
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> details,
    required List<Map<String, dynamic>> payment,
  }) async {
    if (details.isEmpty) {
      throw ArgumentError('At least one bill detail is required.');
    }
    final billHeader = Map<String, dynamic>.from(
      UpdFlag.databaseValues(header),
    );
    final refType = billHeader['Ref_Type']?.toString().trim().toUpperCase();
    if (refType != null && refType != 'QS') {
      throw ArgumentError('Quick Service bills must use Ref_Type QS.');
    }
    billHeader['Ref_Type'] = 'QS';

    final response = await _client.post(
      await _uri(),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'header': billHeader,
        'details': details.map(UpdFlag.databaseValues).toList(),
        'payment': payment.map(UpdFlag.databaseValues).toList(),
      }),
    );
    return _payloadFromResponse(response, 'Create Quick Service bill');
  }

  Future<Uri> _uri() async {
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
      pathSegments: [...segments, 'api', 'bills'],
      queryParameters: base.queryParameters,
    );
  }

  dynamic _payloadFromResponse(http.Response response, String operation) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      String detail = '';
      try {
        final body = jsonDecode(response.body);
        if (body is Map) {
          final message = body['message'] ?? body['error'];
          if (message is String) detail = message;
        }
      } on FormatException {
        // Non-JSON error responses have no API message to display.
      }
      throw Exception(
        '$operation failed (HTTP ${response.statusCode})'
        '${detail.isEmpty ? '.' : ': $detail'}',
      );
    }
    if (response.body.trim().isEmpty) return null;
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
