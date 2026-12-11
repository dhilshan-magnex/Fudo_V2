import 'package:http/http.dart' as http;
import 'ordercreation/transaction_server.dart';

class KdsMasterServerApi {
  KdsMasterServerApi({http.Client? client, String? baseUrl})
    : _api = TransactionServerApi(client: client, baseUrl: baseUrl);

  static const String _resource = 'kds-master';

  final TransactionServerApi _api;

  Future<List<Map<String, dynamic>>> getKdsList() {
    return _api.getAll(_resource, operation: 'Get KDS master');
  }

  /// One KDS, or null when KDS_ID does not exist.
  Future<Map<String, dynamic>?> getKds(String kdsId) {
    final id = TransactionServerApi.text(kdsId, 'KDS_ID', 50, required: true)!;
    return _api.getByKey(_resource, [id], operation: 'Get KDS $id');
  }

  
  Future<Map<String, dynamic>> createKds({
    required String kdsId,
    String? kdsName,
    String? ip,
    String? kdsType,
  }) {
    return _api.create(_resource, {
      'KDS_ID': TransactionServerApi.text(kdsId, 'KDS_ID', 50, required: true),
      'KDS_Name': TransactionServerApi.text(kdsName, 'KDS_Name', 50),
      'IP': TransactionServerApi.text(ip, 'IP', 100),
      'KDS_Type': TransactionServerApi.text(kdsType, 'KDS_Type', 10),
    }, operation: 'Create KDS');
  }
}
