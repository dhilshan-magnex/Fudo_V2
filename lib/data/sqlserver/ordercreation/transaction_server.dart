import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/server_settings.dart';
import '../../api/api_http_client.dart';


class TransactionServerApi {
  TransactionServerApi({http.Client? client, String? baseUrl})
    : _client = client ?? ApiHttpClient.instance,
      _baseUrl = (baseUrl ?? '').trim();

  final http.Client _client;
  final String _baseUrl;

  static const Map<String, String> _acceptHeaders = {
    'Accept': 'application/json',
  };
  static const Map<String, String> _jsonHeaders = {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  // ---------------------------------------------------------------------------
  // GET / POST
  // ---------------------------------------------------------------------------

  /// Collection GET: every row of [resource], ordered by its lookup key.
  Future<List<Map<String, dynamic>>> getAll(
    String resource, {
    String? operation,
  }) async {
    final op = operation ?? 'Get $resource';
    final response = await _client.get(
      await _uri(resource),
      headers: _acceptHeaders,
    );
    final data = _dataFromResponse(response, op);
    if (data is! List || data.any((row) => row is! Map)) {
      throw FormatException('$op returned invalid data.');
    }
    return data.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  /// Lookup GET by key or key pair. Each key value is sent as its own
  /// URL segment. Returns null when the server answers 404.
  Future<Map<String, dynamic>?> getByKey(
    String resource,
    List<Object> keys, {
    String? operation,
  }) async {
    final op = operation ?? 'Get $resource';
    final response = await _client.get(
      await _uri(resource, keys: _keySegments(keys)),
      headers: _acceptHeaders,
    );
    if (response.statusCode == 404) return null;
    return _objectFromResponse(response, op);
  }

  /// POST: creates a row and returns the created object.
  /// Null values are omitted from the request body.
  /// Throws [TransactionConflictException] when the row already exists.
  Future<Map<String, dynamic>> create(
    String resource,
    Map<String, dynamic> body, {
    String? operation,
  }) async {
    final op = operation ?? 'Create $resource';
    final payload = <String, dynamic>{
      for (final entry in body.entries)
        if (entry.value != null) entry.key: _jsonValue(entry.value),
    };
    final response = await _client.post(
      await _uri(resource),
      headers: _jsonHeaders,
      body: jsonEncode(payload),
    );
    return _objectFromResponse(response, op);
  }

  // ---------------------------------------------------------------------------
  // Request field helpers (validate before sending; server returns 400 too)
  // ---------------------------------------------------------------------------

  /// Text field limited to [maxLength] characters.
  static String? text(
    String? value,
    String field,
    int maxLength, {
    bool required = false,
    bool trim = true,
  }) {
    final result = trim ? value?.trim() : value;
    if (result == null || result.isEmpty) {
      if (required) throw ArgumentError('$field is required');
      return result;
    }
    if (result.length > maxLength) {
      throw ArgumentError('$field must be at most $maxLength characters');
    }
    return result;
  }

  /// Signed 32-bit integer field.
  static int? int32(int? value, String field, {bool required = false}) {
    if (value == null) {
      if (required) throw ArgumentError('$field is required');
      return null;
    }
    if (value < -2147483648 || value > 2147483647) {
      throw ArgumentError('$field must be a signed 32-bit integer');
    }
    return value;
  }

  /// decimal(precision, scale) field. Accepts a num or a decimal string and
  /// returns it as a decimal string, so full precision is kept on the wire.
  static String? decimal(
    Object? value,
    String field,
    int precision,
    int scale, {
    bool required = false,
  }) {
    if (value == null || (value is String && value.trim().isEmpty)) {
      if (required) throw ArgumentError('$field is required');
      return null;
    }

    String text;
    if (value is int) {
      text = value.toString();
    } else if (value is double) {
      if (!value.isFinite) throw ArgumentError('$field must be a number');
      text = value.toString();
      if (text.contains('e') || text.contains('E')) {
        throw ArgumentError('$field is out of range; send it as a string');
      }
    } else if (value is String) {
      text = value.trim();
    } else {
      throw ArgumentError('$field must be a number or a decimal string');
    }

    final match = RegExp(r'^([+-]?)(\d*)(?:\.(\d*))?$').firstMatch(text);
    final whole = match?.group(2) ?? '';
    var fraction = match?.group(3) ?? '';
    if (match == null || (whole.isEmpty && fraction.isEmpty)) {
      throw ArgumentError('$field must be a decimal number');
    }
    // Trailing fractional zeros do not count toward the scale.
    fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
    final wholeDigits = whole.replaceFirst(RegExp(r'^0+'), '');
    if (fraction.length > scale) {
      throw ArgumentError(
        '$field allows at most $scale fractional digit${scale == 1 ? '' : 's'}',
      );
    }
    if (wholeDigits.length > precision - scale) {
      throw ArgumentError(
        '$field allows at most ${precision - scale} integer digits',
      );
    }
    final sign = match.group(1) == '-' ? '-' : '';
    final normalized =
        '${wholeDigits.isEmpty ? '0' : wholeDigits}'
        '${fraction.isEmpty ? '' : '.$fraction'}';
    return normalized == '0' ? '0' : '$sign$normalized';
  }

  /// Date/time field sent as an ISO 8601 UTC timestamp.
  static String? dateTime(
    DateTime? value,
    String field, {
    bool required = false,
  }) {
    if (value == null) {
      if (required) throw ArgumentError('$field is required');
      return null;
    }
    return value.toUtc().toIso8601String();
  }

  /// Date-only field (`yyyy-MM-dd`); the server reads it as midnight UTC.
  static String? date(DateTime? value, String field, {bool required = false}) {
    if (value == null) {
      if (required) throw ArgumentError('$field is required');
      return null;
    }
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year.toString().padLeft(4, '0')}-'
        '${two(value.month)}-${two(value.day)}';
  }

  /// Date/time field that keeps the calendar day: a value with no time part
  /// is sent as `yyyy-MM-dd`, anything else as an ISO 8601 UTC timestamp.
  static String? dateOrDateTime(
    DateTime? value,
    String field, {
    bool required = false,
  }) {
    if (value == null) {
      if (required) throw ArgumentError('$field is required');
      return null;
    }
    final dateOnly =
        value.hour == 0 &&
        value.minute == 0 &&
        value.second == 0 &&
        value.millisecond == 0 &&
        value.microsecond == 0;
    return dateOnly ? date(value, field) : dateTime(value, field);
  }

  // ---------------------------------------------------------------------------
  // Response field helpers (decimals and SQL numerics may arrive as strings)
  // ---------------------------------------------------------------------------

  static int? readInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  static double? readDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  static DateTime? readDateTime(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString().trim());
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  List<String> _keySegments(List<Object> keys) {
    if (keys.isEmpty) throw ArgumentError('A lookup key is required');
    return [
      for (var i = 0; i < keys.length; i++)
        _keySegment(keys[i], 'key ${i + 1}'),
    ];
  }

  String _keySegment(Object key, String name) {
    final segment = key is DateTime
        ? key.toUtc().toIso8601String()
        : key.toString().trim();
    if (segment.isEmpty) throw ArgumentError('Lookup $name is required');
    return segment;
  }

  Object? _jsonValue(Object? value) =>
      value is DateTime ? value.toUtc().toIso8601String() : value;

  Future<Uri> _uri(String resource, {List<String> keys = const []}) async {
    final baseUrl = _baseUrl.isNotEmpty
        ? _baseUrl
        : (await ServerSettings.getBaseUrl() ?? '').trim();
    if (baseUrl.isEmpty) {
      throw StateError('Enter the Node.js API server address in device setup.');
    }
    final resourceSegments = resource
        .split('/')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (resourceSegments.isEmpty) {
      throw ArgumentError('A resource path is required');
    }
    final base = Uri.parse(baseUrl);
    // pathSegments are percent-encoded individually by Uri.
    return base.replace(
      pathSegments: [
        ...base.pathSegments.where((s) => s.isNotEmpty),
        'api',
        ...resourceSegments,
        ...keys,
      ],
    );
  }

  Map<String, dynamic> _objectFromResponse(
    http.Response response,
    String operation,
  ) {
    final data = _dataFromResponse(response, operation);
    if (data is Map) return Map<String, dynamic>.from(data);
    throw FormatException('$operation returned invalid data.');
  }

  dynamic _dataFromResponse(http.Response response, String operation) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TransactionApiException.fromResponse(response, operation);
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw FormatException('$operation returned an invalid response.');
    }
    if (decoded is! Map) {
      throw FormatException('$operation returned an invalid response.');
    }
    if (decoded['success'] == false) {
      throw TransactionApiException(
        operation: operation,
        statusCode: response.statusCode,
        message: decoded['message']?.toString(),
        url: response.request?.url,
      );
    }
    return decoded['data'];
  }
}

/// Error returned by the Setup and Transaction API.
class TransactionApiException implements Exception {
  TransactionApiException({
    required this.operation,
    required this.statusCode,
    this.message,
    this.url,
  });

  factory TransactionApiException.fromResponse(
    http.Response response,
    String operation,
  ) {
    String? message;
    try {
      final body = jsonDecode(response.body);
      if (body is Map) {
        final value = body['message'] ?? body['error'];
        if (value is String && value.trim().isNotEmpty) message = value;
      }
    } on FormatException {
      // HTML or empty error responses have no API message to display.
    }
    final url = response.request?.url;
    return switch (response.statusCode) {
      400 => TransactionValidationException(operation, message, url),
      404 => TransactionNotFoundException(operation, message, url),
      409 => TransactionConflictException(operation, message, url),
      _ => TransactionApiException(
        operation: operation,
        statusCode: response.statusCode,
        message: message,
        url: url,
      ),
    };
  }

  final String operation;
  final int statusCode;
  final String? message;
  final Uri? url;

  @override
  String toString() =>
      '$operation failed (HTTP $statusCode)'
      '${message == null ? '.' : ': $message'}'
      '${url == null ? '' : '\nURL: $url'}';
}

/// 400: invalid input or keys.
class TransactionValidationException extends TransactionApiException {
  TransactionValidationException(String operation, String? message, Uri? url)
    : super(operation: operation, statusCode: 400, message: message, url: url);
}

/// 404: the looked-up row does not exist.
class TransactionNotFoundException extends TransactionApiException {
  TransactionNotFoundException(String operation, String? message, Uri? url)
    : super(operation: operation, statusCode: 404, message: message, url: url);
}

/// 409: duplicate create or ambiguous lookup.
class TransactionConflictException extends TransactionApiException {
  TransactionConflictException(String operation, String? message, Uri? url)
    : super(operation: operation, statusCode: 409, message: message, url: url);
}
