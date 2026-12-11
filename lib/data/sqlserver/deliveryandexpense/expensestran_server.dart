import 'package:http/http.dart' as http;
import '../ordercreation/transaction_server.dart';

class ExpensesTranServerApi {
  ExpensesTranServerApi({http.Client? client, String? baseUrl})
    : _api = TransactionServerApi(client: client, baseUrl: baseUrl);

  static const String _resource = 'expenses-tran';

  final TransactionServerApi _api;

  Future<List<Map<String, dynamic>>> getExpenses() {
    return _api.getAll(_resource, operation: 'Get expenses');
  }


  Future<Map<String, dynamic>?> getExpense(int rowIndex) {
    TransactionServerApi.int32(rowIndex, 'Row_Index', required: true);
    return _api.getByKey(_resource, [
      rowIndex,
    ], operation: 'Get expense $rowIndex');
  }

 
  Future<Map<String, dynamic>> createExpense({
    String? entryCode,
    String? expenseType,
    String? expenseTypeCode,
    String? vendorCode,
    String? vendorName,
    String? description,
    Object? tranAmount,
    DateTime? salesDate,
    DateTime? entryDate,
    int? flag,
    String? paymentMode,
  }) {
    return _api.create(_resource, {
      'Entry_Code': TransactionServerApi.text(entryCode, 'Entry_Code', 10),
      'Expense_Type': TransactionServerApi.text(expenseType, 'Expense_Type', 2),
      'Expense_Type_Code': TransactionServerApi.text(
        expenseTypeCode,
        'Expense_Type_Code',
        5,
      ),
      'Vendor_Code': TransactionServerApi.text(vendorCode, 'Vendor_Code', 20),
      'Vendor_Name': TransactionServerApi.text(vendorName, 'Vendor_Name', 100),
      'Description': TransactionServerApi.text(description, 'Description', 30),
      'Tran_Amount': TransactionServerApi.decimal(
        tranAmount,
        'Tran_Amount',
        18,
        2,
      ),
      'Sales_Date': TransactionServerApi.dateOrDateTime(
        salesDate,
        'Sales_Date',
      ),
      'Entry_Date': TransactionServerApi.dateOrDateTime(
        entryDate,
        'Entry_Date',
      ),
      'Flag': TransactionServerApi.int32(flag, 'Flag'),
      'Payment_Mode': TransactionServerApi.text(paymentMode, 'Payment_Mode', 2),
    }, operation: 'Create expense');
  }

  static int? rowIndexOf(Map<String, dynamic> row) =>
      TransactionServerApi.readInt(row['Row_Index']);
}
