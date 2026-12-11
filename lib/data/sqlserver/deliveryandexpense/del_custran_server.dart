import 'package:http/http.dart' as http;
import '../ordercreation/transaction_server.dart';


class DelCusTranServerApi {
  DelCusTranServerApi({http.Client? client, String? baseUrl})
    : _api = TransactionServerApi(client: client, baseUrl: baseUrl);

  static const String _resource = 'delivery-customer-tran';
  static final RegExp _integer18 = RegExp(r'^-?\d{1,18}$');

  final TransactionServerApi _api;

  Future<List<Map<String, dynamic>>> getTransactions() {
    return _api.getAll(
      _resource,
      operation: 'Get delivery customer transactions',
    );
  }

  /// One transaction, or null when Row_ID does not exist.
  Future<Map<String, dynamic>?> getTransaction(Object rowId) {
    final id = _integerString(rowId, 'Row_ID', required: true)!;
    return _api.getByKey(_resource, [
      id,
    ], operation: 'Get delivery customer transaction $id');
  }

 
  Future<Map<String, dynamic>> createTransaction({
    String? customerCode,
    Object? billNo,
    DateTime? salesDate,
    String? tranType,
    String? menuId,
    String? tranDescription,
    Object? tranQty,
    Object? tranAmount,
  }) {
    return _api.create(_resource, {
      'Customer_Code': TransactionServerApi.text(
        customerCode,
        'Customer_Code',
        15,
      ),
      'Bill_No': _integerString(billNo, 'Bill_No'),
      'Sales_Date': _salesDate(salesDate),
      'Tran_Type': TransactionServerApi.text(tranType, 'Tran_Type', 4),
      'Menu_ID': TransactionServerApi.text(menuId, 'Menu_ID', 20),
      'Tran_Description': TransactionServerApi.text(
        tranDescription,
        'Tran_Description',
        40,
      ),
      'Tran_Qty': TransactionServerApi.decimal(tranQty, 'Tran_Qty', 18, 3),
      'Tran_Amount': TransactionServerApi.decimal(
        tranAmount,
        'Tran_Amount',
        18,
        3,
      ),
    }, operation: 'Create delivery customer transaction');
  }

  static int? rowIdOf(Map<String, dynamic> row) =>
      TransactionServerApi.readInt(row['Row_ID']);

  static int? billNoOf(Map<String, dynamic> row) =>
      TransactionServerApi.readInt(row['Bill_No']);

 
  static String? _integerString(
    Object? value,
    String field, {
    bool required = false,
  }) {
    if (value == null || (value is String && value.trim().isEmpty)) {
      if (required) throw ArgumentError('$field is required');
      return null;
    }
    if (value is! int && value is! String) {
      throw ArgumentError('$field must be an integer');
    }
    final text = value.toString().trim();
    if (!_integer18.hasMatch(text)) {
      throw ArgumentError('$field must be an integer of up to 18 digits');
    }
    return text;
  }


  static String? _salesDate(DateTime? value) {
    if (value == null) return null;
    final dateOnly =
        value.hour == 0 &&
        value.minute == 0 &&
        value.second == 0 &&
        value.millisecond == 0 &&
        value.microsecond == 0;
    return dateOnly
        ? TransactionServerApi.date(value, 'Sales_Date')
        : TransactionServerApi.dateTime(value, 'Sales_Date');
  }
}
