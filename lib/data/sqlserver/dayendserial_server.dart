import '../../core/config/server_settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/api_http_client.dart';

/// Read-only. The server's billing (POST /api/bills) creates the next
/// Day_End_Serial row when the active bill header table is empty, the same
/// rule client type 1 uses locally in DayEndSerialService.
class DayEndSerialServerApi {
  DayEndSerialServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getDayEndSerials() async {
    final response = await _client.get(
      await _uri(['day-end-serial']),
      headers: const {'Accept': 'application/json'},
    );
    return _rowsFromResponse(response, 'Get day end serials');
  }

  /// Returns the day end serial, or `null` when the server answers 404.
  Future<Map<String, dynamic>?> getDayEndSerial(int eodSerial) async {
    if (eodSerial < 0) {
      throw ArgumentError('EOD_Serial must be a non-negative integer.');
    }
    final response = await _client.get(
      await _uri(['day-end-serial', eodSerial.toString()]),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;

    final payload = _payloadFromResponse(response, 'Get day end serial');
    final data = payload['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) {
      if (data.isEmpty) return null;
      if (data.first is Map) return Map<String, dynamic>.from(data.first);
    }
    throw const FormatException('Get day end serial returned invalid data.');
  }

  /// The Sales_Date (yyyy-MM-dd) of the highest EOD_Serial, or `null` when
  /// the server has no day end serial yet.
  Future<String?> getLatestSalesDate() async {
    Map<String, dynamic>? latest;
    num? latestSerial;
    for (final row in await getDayEndSerials()) {
      final serial = _asNum(row['EOD_Serial']);
      final salesDate = row['Sales_Date']?.toString().trim() ?? '';
      if (serial == null || salesDate.isEmpty) continue;
      if (latestSerial == null || serial > latestSerial) {
        latestSerial = serial;
        latest = row;
      }
    }
    if (latest == null) return null;
    final salesDate = latest['Sales_Date'].toString().trim();
    // "2026-12-02T00:00:00.000Z" -> "2026-12-02". Take the date part as sent
    // so a UTC midnight is not shifted to the previous day locally.
    return salesDate.length >= 10 ? salesDate.substring(0, 10) : salesDate;
  }

  num? _asNum(Object? value) =>
      value is num ? value : num.tryParse(value?.toString() ?? '');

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
