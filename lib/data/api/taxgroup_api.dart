import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_http_client.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/config/api_config.dart';
import '../database/db_manager.dart';
import '../sqlserver/datasync/server_master_sync.dart';

class TaxGroupApi {
  TaxGroupApi({http.Client? client})
    : _client = client ?? ApiHttpClient.instance;

  static const String taxGroupEndpoint = 'taxgroup';

  final http.Client _client;

  Future<TaxGroupSyncResult> syncTaxGroup({
    String? apiUrl,
    Map<String, String>? headers,
    bool clearExistingData = false,
    String? clientType,
    ServerMasterSync? serverSync,
  }) async {
    final rows = await _fetchRows(
      apiUrl ?? ApiConfig.url(TaxGroupApi.taxGroupEndpoint),
      headers: headers,
    );

    // Client type 2 saves to the SQL Server only, never to local SQLite.
    if (DataSourceManager.getDataSource(clientType) == DataSource.api) {
      final server = serverSync ?? ServerMasterSync(client: _client);
      return TaxGroupSyncResult(savedCount: await server.saveTaxGroups(rows));
    }
    return saveTaxGroupRows(rows, clearExistingData: clearExistingData);
  }

  Future<List<Map<String, dynamic>>> _fetchRows(
    String apiUrl, {
    Map<String, String>? headers,
  }) async {
    if (apiUrl.trim().isEmpty) {
      throw Exception('Tax Group API URL is not configured');
    }

    final response = await _client.get(Uri.parse(apiUrl), headers: headers);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Tax Group API failed with status ${response.statusCode}.',
      );
    }

    return TaxGroupPayload.rowsFromJson(jsonDecode(response.body));
  }

  Future<TaxGroupSyncResult> saveTaxGroupRows(
    List<Map<String, dynamic>> rows, {
    bool clearExistingData = false,
  }) async {
    final db = await DBManager.getDatabase(AppDatabase.fudo);

    return db.transaction((txn) async {
      if (clearExistingData) {
        await txn.delete('Tax_Group');
      }

      final savedCount = await _upsertRows(txn, rows);

      return TaxGroupSyncResult(savedCount: savedCount);
    });
  }

  Future<int> _upsertRows(
    Transaction txn,
    List<Map<String, dynamic>> rows,
  ) async {
    var savedCount = 0;

    for (final row in rows) {
      final normalizedRow = _normalizeRow(row);
      final taxCode = normalizedRow['Tax_Code'];
      final taxGroupCode = normalizedRow['Tax_Group_Code'];

      if ((taxCode == null || taxCode.toString().trim().isEmpty) &&
          (taxGroupCode == null || taxGroupCode.toString().trim().isEmpty)) {
        continue;
      }

      await txn.insert(
        'Tax_Group',
        normalizedRow,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      savedCount++;
    }

    return savedCount;
  }

  Map<String, dynamic> _normalizeRow(Map<String, dynamic> row) {
    final normalizedRow = <String, dynamic>{};

    for (final column in TaxGroupPayload.columns) {
      final value = _readValue(row, column);
      if (value != null) {
        normalizedRow[column] = value;
      }
    }

    return normalizedRow;
  }

  dynamic _readValue(Map<String, dynamic> row, String columnName) {
    if (row.containsKey(columnName)) return row[columnName];

    final normalizedColumnName = _normalizeKey(columnName);

    for (final entry in row.entries) {
      if (_normalizeKey(entry.key) == normalizedColumnName) {
        return entry.value;
      }
    }

    return null;
  }

  String _normalizeKey(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toLowerCase();
  }
}

class TaxGroupPayload {
  static const columns = {'Tax_Code', 'Tax_Group_Code', 'Tax_Group_Name'};

  static List<Map<String, dynamic>> rowsFromJson(dynamic json) {
    final root = _unwrapRoot(json);

    if (root is List) {
      return _asRows(root);
    }

    if (root is Map) {
      final map = Map<String, dynamic>.from(root);

      if (_looksLikeTaxGroupRow(map)) {
        return [map];
      }

      for (final value in map.values) {
        final rows = _asRows(value);

        if (rows.isNotEmpty) {
          return rows;
        }

        if (value is Map) {
          final row = Map<String, dynamic>.from(value);
          if (_looksLikeTaxGroupRow(row)) {
            return [row];
          }
        }
      }
    }

    return const [];
  }

  static dynamic _unwrapRoot(dynamic json) {
    var current = json;

    while (current is Map) {
      final map = Map<String, dynamic>.from(current);

      if (map.containsKey('data')) {
        current = map['data'];
      } else if (map.containsKey('result')) {
        current = map['result'];
      } else if (map.containsKey('payload')) {
        current = map['payload'];
      } else {
        return current;
      }
    }

    return current;
  }

  static bool _looksLikeTaxGroupRow(Map<String, dynamic> row) {
    return _readValue(row, 'Tax_Code') != null ||
        _readValue(row, 'Tax_Group_Code') != null ||
        _readValue(row, 'Tax_Group_Name') != null;
  }

  static dynamic _readValue(Map<String, dynamic> row, String columnName) {
    if (row.containsKey(columnName)) return row[columnName];

    final normalizedColumnName = _normalizeKey(columnName);

    for (final entry in row.entries) {
      if (_normalizeKey(entry.key) == normalizedColumnName) {
        return entry.value;
      }
    }

    return null;
  }

  static List<Map<String, dynamic>> _asRows(dynamic value) {
    if (value is! List) return const [];

    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  static String _normalizeKey(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toLowerCase();
  }
}

class TaxGroupSyncResult {
  const TaxGroupSyncResult({required this.savedCount});

  final int savedCount;
}
