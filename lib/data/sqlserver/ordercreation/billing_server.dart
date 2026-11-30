import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../../core/session/session_provider.dart';
import '../../api/api_http_client.dart';
import 'updflag_server.dart';

/// API client for working with saved bills by bill number.
class BillingApi {
  BillingApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();
  static const Set<String> updatableRefTypes = {'TO', 'OL'};
  final http.Client _client;
  final String _baseUrl;

 
  Future<Map<String, dynamic>> getBill(int billNo) async {
    _validateBillNo(billNo);
    final response = await _client.get(
      await _uri([billNo.toString()]),
      headers: const {'Accept': 'application/json'},
    );
    final data = _payloadFromResponse(response, 'Load bill $billNo');
    if (data is! Map) {
      throw FormatException('Load bill $billNo returned invalid data.');
    }
    return _loadedBill(Map<String, dynamic>.from(data));
  }

  //POST /api/bills/:billNo/payment – pays a saved order from any POS.
  Future<dynamic> payBill({
    required int billNo,
    required String paymentType,
    required String paymentCode,
    required num amount,
    required String counterNo,
    required String cashierCode,
  }) async {
    _validateBillNo(billNo);
    _validateText(paymentType, 'Payment_Type');
    _validateText(paymentCode, 'Payment_Code');
    _validateText(counterNo, 'Counter_No');
    _validateText(cashierCode, 'Cashier_Code');
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError('Amount must be greater than zero.');
    }

    final response = await _client.post(
      await _uri([billNo.toString(), 'payment']),
      headers: _jsonHeaders,
      body: jsonEncode({
        'Payment_Type': paymentType,
        'Payment_Code': paymentCode,
        'Amount': amount,
        'Counter_No': counterNo,
        'Cashier_Code': cashierCode,
      }),
    );
    return _payloadFromResponse(response, 'Pay bill $billNo');
  }

  //PUT/api/bills/
  Future<dynamic> updateBill({
    required int billNo,
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> details,
  }) async {
    _validateBillNo(billNo);
    if (details.isEmpty) {
      throw ArgumentError('At least one bill detail is required.');
    }

    final billHeader = Map<String, dynamic>.from(
      UpdFlag.databaseValues(header),
    );
    final refType = billHeader['Ref_Type']?.toString().trim().toUpperCase();
    if (refType != null &&
        refType.isNotEmpty &&
        !updatableRefTypes.contains(refType)) {
      throw ArgumentError('Only TO / OL orders can be updated.');
    }

    final billDetails = <Map<String, dynamic>>[];
    for (var i = 0; i < details.length; i++) {
      final detail = Map<String, dynamic>.from(
        UpdFlag.databaseValues(details[i]),
      );
      _validateField(detail, 'Menu_ID', 'details[$i]');
      _validateField(detail, 'Tran_Qty', 'details[$i]');
      billDetails.add(detail);
    }

    final response = await _client.put(
      await _uri([billNo.toString()]),
      headers: _jsonHeaders,
      body: jsonEncode({'header': billHeader, 'details': billDetails}),
    );
    return _payloadFromResponse(response, 'Update bill $billNo');
  }

  static const Map<String, String> _jsonHeaders = {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };


  Map<String, dynamic> _loadedBill(Map<String, dynamic> bill) {
    final clientType = SessionProvider.currentClientType;
    final hasParts = bill['header'] is Map || bill['details'] is List;
    if (!hasParts) {
      return Map<String, dynamic>.from(
        UpdFlag.loaded(bill, clientType: clientType),
      );
    }

    final result = Map<String, dynamic>.from(bill);
    final header = bill['header'];
    if (header is Map) {
      result['header'] = Map<String, dynamic>.from(
        UpdFlag.loaded(
          Map<String, dynamic>.from(header),
          clientType: clientType,
        ),
      );
    }
    for (final key in const ['details', 'payment']) {
      final rows = bill[key];
      if (rows is List) {
        result[key] = UpdFlag.loadedRows(
          rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)),
          clientType: clientType,
        );
      }
    }
    return result;
  }

  void _validateBillNo(int billNo) {
    if (billNo <= 0) throw ArgumentError('Bill number must be positive.');
  }

  void _validateText(String value, String field) {
    if (value.trim().isEmpty) throw ArgumentError('$field is required.');
  }

  void _validateField(Map<String, dynamic> row, String field, String where) {
    final value = row[field];
    if (value == null || value.toString().trim().isEmpty) {
      throw ArgumentError('$field is required in $where.');
    }
  }

  Future<Uri> _uri(List<String> extraSegments) async {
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
      pathSegments: [...segments, 'api', 'bills', ...extraSegments],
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
