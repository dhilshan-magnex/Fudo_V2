import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../api/api_http_client.dart';
import 'updflag.dart';

// API client for Table Order bills (`Ref_Type == TO`).

class TableOrderApi {
  TableOrderApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  static const String refType = 'TO';

  final http.Client _client;
  final String _baseUrl;

  /// POST /api/bills – saves a Table Order without payment.

  ///
  /// [refType] defaults to `TO`; other unpaid order types (QS, TA, DL) can be
  /// saved through the same endpoint by passing their own Ref_Type.
  Future<TableOrderResult> createBill({
    required Map<String, dynamic> header,
    required List<Map<String, dynamic>> details,
    String refType = TableOrderApi.refType,
  }) async {
    if (details.isEmpty) {
      throw ArgumentError('At least one bill detail is required.');
    }
    final billRefType = refType.trim().toUpperCase();
    if (billRefType.isEmpty) throw ArgumentError('Ref_Type is required.');

    final billHeader = Map<String, dynamic>.from(
      UpdFlag.databaseValues(header),
    );
    final headerRefType = billHeader['Ref_Type']
        ?.toString()
        .trim()
        .toUpperCase();
    if (headerRefType != null &&
        headerRefType.isNotEmpty &&
        headerRefType != billRefType) {
      throw ArgumentError(
        'Header Ref_Type $headerRefType does not match $billRefType.',
      );
    }
    billHeader['Ref_Type'] = billRefType;
    _validateRequired(billHeader, 'Ref_No', 'header');

    final billDetails = <Map<String, dynamic>>[];
    for (var i = 0; i < details.length; i++) {
      final detail = Map<String, dynamic>.from(
        UpdFlag.databaseValues(details[i]),
      );
      _validateRequired(detail, 'Menu_ID', 'details[$i]');
      _validateRequired(detail, 'Tran_Qty', 'details[$i]');
      billDetails.add(detail);
    }

    final response = await _client.post(
      await _uri(),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'header': billHeader, 'details': billDetails}),
    );
    final data = _payloadFromResponse(response, 'Create Table Order bill');
    if (data is! Map) {
      throw FormatException('Create Table Order bill returned invalid data.');
    }
    return TableOrderResult.fromJson(Map<String, dynamic>.from(data));
  }

  void _validateRequired(Map<String, dynamic> row, String field, String where) {
    final value = row[field];
    if (value == null || value.toString().trim().isEmpty) {
      throw ArgumentError('$field is required in $where.');
    }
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

/// Response of POST /api/bills for a Table Order.
class TableOrderResult {
  const TableOrderResult({
    required this.billNo,
    required this.eodSerial,
    required this.billAmount,
    required this.paid,
  });

  factory TableOrderResult.fromJson(Map<String, dynamic> json) {
    num? asNum(Object? value) =>
        value is num ? value : num.tryParse(value?.toString() ?? '');

    final billNo = asNum(json['billNo']);
    if (billNo == null) {
      throw const FormatException('Create Table Order bill returned no billNo.');
    }
    final paid = json['paid'];
    return TableOrderResult(
      billNo: billNo.toInt(),
      eodSerial: asNum(json['eodSerial'])?.toInt(),
      billAmount: asNum(json['billAmount']) ?? 0,
      paid: paid == true || paid == 1 || paid?.toString() == 'true',
    );
  }

  final int billNo;
  final int? eodSerial;
  final num billAmount;
  final bool paid;

  Map<String, dynamic> toJson() => {
    'billNo': billNo,
    'eodSerial': eodSerial,
    'billAmount': billAmount,
    'paid': paid,
  };
}
