import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../api/api_http_client.dart';


// GET /api/bills/history/details
class BillHistoryDetailApi {
  BillHistoryDetailApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  static const int defaultLimit = 100;
  static const int maxLimit = 500;

  
  Future<({List<Map<String, dynamic>> rows, String? nextAfterRowId})>
  getDetails({
    String? eodSerial,
    String? billNo,
    int? limit,
    String? afterRowId,
  }) async {
    final response = await _client.get(
      await _uri(
        _query(
          eodSerial: eodSerial,
          billNo: billNo,
          limit: limit,
          afterRowId: afterRowId,
        ),
      ),
      headers: const {'Accept': 'application/json'},
    );
    return _pageFromResponse(response, 'Get bill history details');
  }

  /// Reads every page matching the filters and returns all rows.
  Future<List<Map<String, dynamic>>> getAllDetails({
    String? eodSerial,
    String? billNo,
    int pageSize = maxLimit,
  }) async {
    final rows = <Map<String, dynamic>>[];
    String? cursor;
    do {
      final page = await getDetails(
        eodSerial: eodSerial,
        billNo: billNo,
        limit: pageSize,
        afterRowId: cursor,
      );
      rows.addAll(page.rows);
      if (page.nextAfterRowId == cursor) break; // guard against a stuck cursor
      cursor = page.nextAfterRowId;
    } while (cursor != null);
    return rows;
  }

  Map<String, String> _query({
    String? eodSerial,
    String? billNo,
    int? limit,
    String? afterRowId,
  }) {
    final query = <String, String>{};
    if (eodSerial != null) {
      final serial = eodSerial.trim();
      if (serial.isEmpty || serial.length > 8) {
        throw ArgumentError('EOD_Serial must be 1 to 8 characters.');
      }
      query['EOD_Serial'] = serial;
    }
    if (billNo != null) {
      final bill = billNo.trim();
      if (!RegExp(r'^-?\d{1,18}(\.\d{1,3})?$').hasMatch(bill)) {
        throw ArgumentError(
          'Bill_No must be a decimal with up to 18 integer and 3 fractional digits.',
        );
      }
      query['Bill_No'] = bill;
    }
    if (limit != null) {
      if (limit < 1 || limit > maxLimit) {
        throw ArgumentError('limit must be between 1 and $maxLimit.');
      }
      query['limit'] = limit.toString();
    }
    if (afterRowId != null) {
      final cursor = afterRowId.trim();
      if (!RegExp(r'^-?\d{1,18}$').hasMatch(cursor)) {
        throw ArgumentError('afterRowId must be an integer of up to 18 digits.');
      }
      query['afterRowId'] = cursor;
    }
    return query;
  }

  Future<Uri> _uri(Map<String, String> query) async {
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
        'bills',
        'history',
        'details',
      ],
      queryParameters: query.isEmpty ? null : query,
    );
  }

  ({List<Map<String, dynamic>> rows, String? nextAfterRowId}) _pageFromResponse(
    http.Response response,
    String operation,
  ) {
    final payload = _payloadFromResponse(response, operation);
    final data = payload['data'];
    if (data is! List || data.any((row) => row is! Map)) {
      throw FormatException('$operation returned invalid data.');
    }
    final next = payload['nextAfterRowId'];
    return (
      rows: data.map((row) => Map<String, dynamic>.from(row as Map)).toList(),
      nextAfterRowId: next?.toString(),
    );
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
