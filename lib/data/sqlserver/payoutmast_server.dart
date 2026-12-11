import 'package:http/http.dart' as http;
import 'ordercreation/transaction_server.dart';


class PayoutMastServerApi {
  PayoutMastServerApi({http.Client? client, String? baseUrl})
    : _api = TransactionServerApi(client: client, baseUrl: baseUrl);

  static const String _resource = 'payout-master';
  static const int descriptionMaxLength = 100;

  final TransactionServerApi _api;

 
  Future<List<Map<String, dynamic>>> getPayouts() {
    return _api.getAll(_resource, operation: 'Get payouts');
  }

  /// One payout, or null when Payout_Code does not exist.
  Future<Map<String, dynamic>?> getPayout(int payoutCode) {
    _validatePayoutCode(payoutCode);
    return _api.getByKey(
      _resource,
      [payoutCode],
      operation: 'Get payout $payoutCode',
    );
  }

  Future<Map<String, dynamic>> createPayout({String? payoutDescription}) {
    return _api.create(_resource, {
      'Payout_Description': TransactionServerApi.text(
        payoutDescription,
        'Payout_Description',
        descriptionMaxLength,
      ),
    }, operation: 'Create payout');
  }

  /// Reads Payout_Code from a row returned by this API.
  static int? payoutCodeOf(Map<String, dynamic> row) =>
      TransactionServerApi.readInt(row['Payout_Code']);

  void _validatePayoutCode(int payoutCode) {
    TransactionServerApi.int32(payoutCode, 'Payout_Code', required: true);
  }
}
