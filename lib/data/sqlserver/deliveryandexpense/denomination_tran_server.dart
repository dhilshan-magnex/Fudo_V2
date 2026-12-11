import 'package:http/http.dart' as http;
import '../ordercreation/transaction_server.dart';


class DenominationTranServerApi {
  DenominationTranServerApi({http.Client? client, String? baseUrl})
    : _api = TransactionServerApi(client: client, baseUrl: baseUrl);

  static const String _resource = 'denomination-tran';

  final TransactionServerApi _api;

  Future<List<Map<String, dynamic>>> getDenominations() {
    return _api.getAll(_resource, operation: 'Get denomination transactions');
  }

  /// One denomination row, or null when Row_ID does not exist.
  Future<Map<String, dynamic>?> getDenomination(int rowId) {
    TransactionServerApi.int32(rowId, 'Row_ID', required: true);
    return _api.getByKey(_resource, [
      rowId,
    ], operation: 'Get denomination transaction $rowId');
  }


  Future<Map<String, dynamic>> createDenomination({
    DateTime? salesDate,
    DateTime? tranDate,
    String? userId,
    String? valueName,
    Object? valueDigit,
    int? valueQty,
    String? cashierCode,
    Object? tranAmount,
    String? rowType,
    int? eodSerial,
  }) {
    return _api.create(_resource, {
      'Sales_Date': TransactionServerApi.dateOrDateTime(
        salesDate,
        'Sales_Date',
      ),
      'Tran_Date': TransactionServerApi.dateTime(tranDate, 'Tran_Date'),
      'User_ID': TransactionServerApi.text(userId, 'User_ID', 20),
      'Value_Name': TransactionServerApi.text(valueName, 'Value_Name', 30),
      'Value_Digit': TransactionServerApi.decimal(
        valueDigit,
        'Value_Digit',
        30,
        4,
      ),
      'Value_Qty': TransactionServerApi.int32(valueQty, 'Value_Qty'),
      'Cashier_Code': TransactionServerApi.text(
        cashierCode,
        'Cashier_Code',
        20,
      ),
      'Tran_Amount': TransactionServerApi.decimal(
        tranAmount,
        'Tran_Amount',
        10,
        4,
      ),
      'Row_Type': TransactionServerApi.text(rowType, 'Row_Type', 3),
      'EOD_Serial': TransactionServerApi.int32(eodSerial, 'EOD_Serial'),
    }, operation: 'Create denomination transaction');
  }

  static int? rowIdOf(Map<String, dynamic> row) =>
      TransactionServerApi.readInt(row['Row_ID']);
}
