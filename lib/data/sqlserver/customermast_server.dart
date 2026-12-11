import 'package:http/http.dart' as http;
import 'ordercreation/transaction_server.dart';

// GET / POST for dbo.Customer_Master (`/api/customer-master`).
class CustomerMastServerApi {
  CustomerMastServerApi({http.Client? client, String? baseUrl})
    : _api = TransactionServerApi(client: client, baseUrl: baseUrl);

  static const String _resource = 'customer-master';
  static const int codeMaxLength = 15;
  static const int _maxCodeAttempts = 5;
  final TransactionServerApi _api;

  Future<List<Map<String, dynamic>>> getCustomers() {
    return _api.getAll(_resource, operation: 'Get customers');
  }

  /// One customer, or null when Customer_Code does not exist.
  Future<Map<String, dynamic>?> getCustomer(String customerCode) {
    final code = _code(customerCode);
    return _api.getByKey(_resource, [code], operation: 'Get customer $code');
  }
 
  Future<Map<String, dynamic>> createCustomer({
    required String customerCode,
    String? customerName,
    String? customerAddress,
    String? customerPhone,
    String? customerEmail,
    Object? customerCrLimit,
    Object? customerCurBal,
    String? customerGroup,
    int? customerActive,
  }) {
    return _api.create(_resource, {
      'Customer_Code': _code(customerCode),
      'Customer_Name': _optional(customerName),
      'Customer_Address': _optional(customerAddress),
      'Customer_Phone': _optional(customerPhone),
      'Customer_Email': _optional(customerEmail),
      'Customer_Cr_Limit': _amount(customerCrLimit, 'Customer_Cr_Limit'),
      'Customer_Cur_Bal': _amount(customerCurBal, 'Customer_Cur_Bal'),
      'Customer_Group': _optional(customerGroup),
      'Customer_Active': TransactionServerApi.int32(
        customerActive,
        'Customer_Active',
      ),
    }, operation: 'Create customer');
  }


  Future<Map<String, dynamic>> createCustomerWithNextCode({
    required String codePrefix,
    String? customerName,
    String? customerAddress,
    String? customerPhone,
    String? customerEmail,
    Object? customerCrLimit,
    Object? customerCurBal,
    String? customerGroup,
    int? customerActive,
  }) async {
    for (var attempt = 1; ; attempt++) {
      final code = nextCode(codePrefix, await getCustomers());
      try {
        return await createCustomer(
          customerCode: code,
          customerName: customerName,
          customerAddress: customerAddress,
          customerPhone: customerPhone,
          customerEmail: customerEmail,
          customerCrLimit: customerCrLimit,
          customerCurBal: customerCurBal,
          customerGroup: customerGroup,
          customerActive: customerActive,
        );
      } on TransactionConflictException {
        if (attempt >= _maxCodeAttempts) rethrow;
      }
    }
  }

 
  static String nextCode(String prefix, List<Map<String, dynamic>> customers) {
    final cleanPrefix = prefix.trim();
    var highest = 0;
    for (final row in customers) {
      final code = codeOf(row);
      if (code == null || !code.startsWith(cleanPrefix)) continue;
      final number = int.tryParse(code.substring(cleanPrefix.length));
      if (number != null && number > highest) highest = number;
    }
    final code = '$cleanPrefix${highest + 1}';
    if (code.length > codeMaxLength) {
      throw StateError(
        'No Customer_Code left for prefix "$cleanPrefix" '
        '(max $codeMaxLength characters).',
      );
    }
    return code;
  }

  static String? codeOf(Map<String, dynamic> row) {
    final code = row['Customer_Code']?.toString().trim();
    return code == null || code.isEmpty ? null : code;
  }

  String _code(String customerCode) => TransactionServerApi.text(
    customerCode,
    'Customer_Code',
    codeMaxLength,
    required: true,
  )!;

  // Blank text is left out of the request body.
  String? _optional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  
  String? _amount(Object? value, String field) =>
      TransactionServerApi.decimal(value, field, 18, 3);
}
