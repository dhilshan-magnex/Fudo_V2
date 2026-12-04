import '../../core/config/server_settings.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api/api_http_client.dart';

/// Talks to the Node.js API for SQL table dbo.Function_Button.
///
///   GET  /api/function-master                 -> all function buttons
///   GET  /api/function-master/:Button_Index   -> one (e.g. /api/function-master/1)
///   POST /api/function-master                 -> create a function button
class FunctionMasterServerApi {
  FunctionMasterServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  Future<List<Map<String, dynamic>>> getFunctionButtons() async {
    final response = await _client.get(
      await _uri(['function-master']),
      headers: const {'Accept': 'application/json'},
    );
    return _rowsFromResponse(response, 'Get function buttons');
  }

  /// Returns the function button, or `null` when the server answers 404.
  Future<Map<String, dynamic>?> getFunctionButton(int buttonIndex) async {
    _validateButtonIndex(buttonIndex);
    final response = await _client.get(
      await _uri(['function-master', buttonIndex.toString()]),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;

    final payload = _payloadFromResponse(response, 'Get function button');
    final data = payload['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is List) {
      if (data.isEmpty) return null;
      if (data.first is Map) return Map<String, dynamic>.from(data.first);
    }
    throw const FormatException('Get function button returned invalid data.');
  }

  Future<void> createFunctionButton({
    required int buttonIndex,
    String? funcName,
    String? colorCode,
    String? funcId,
    String? funcImage,
  }) async {
    _validateButtonIndex(buttonIndex);
    _validateLength(funcName, 'Func_Name', 20);
    _validateLength(colorCode, 'Color_Code', 10);
    _validateLength(funcId, 'Func_ID', 20);
    _validateLength(funcImage, 'Func_Image', 100);

    final response = await _client.post(
      await _uri(['function-master']),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'Button_Index': buttonIndex,
        'Func_Name': funcName,
        'Color_Code': colorCode,
        'Func_ID': funcId,
        'Func_Image': funcImage,
      }),
    );
    _payloadFromResponse(response, 'Create function button');
  }

  void _validateButtonIndex(int buttonIndex) {
    if (buttonIndex < 0) {
      throw ArgumentError('Button_Index must be a non-negative integer.');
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
