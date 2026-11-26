import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_http_client.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/config/api_config.dart';
import '../database/db_manager.dart';
import '../sqlserver/datasync/server_master_sync.dart';

class MenuItemApi {
  MenuItemApi({http.Client? client})
    : _client = client ?? ApiHttpClient.instance;

  static const String menuItemEndpoint = 'menuitem';

  final http.Client _client;

  Future<MenuItemSyncResult> syncMenuItems({
    String? apiUrl,
    Map<String, String>? headers,
    bool clearExistingData = false,
    String? clientType,
    ServerMasterSync? serverSync,
  }) async {
    final rows = await _fetchRows(
      apiUrl ?? ApiConfig.url(MenuItemApi.menuItemEndpoint),
      headers: headers,
    );

    if (DataSourceManager.getDataSource(clientType) == DataSource.api) {
      final server = serverSync ?? ServerMasterSync(client: _client);
      return MenuItemSyncResult(savedCount: await server.saveMenuItems(rows));
    }
    return saveMenuItemRows(rows, clearExistingData: clearExistingData);
  }

  Future<List<Map<String, dynamic>>> _fetchRows(
    String apiUrl, {
    Map<String, String>? headers,
  }) async {
    if (apiUrl.trim().isEmpty) {
      throw Exception('Menu Item API URL is not configured');
    }

    final response = await _client.get(Uri.parse(apiUrl), headers: headers);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Menu Item API failed with status ${response.statusCode}.',
      );
    }

    return MenuItemPayload.rowsFromJson(jsonDecode(response.body));
  }

  Future<MenuItemSyncResult> saveMenuItemRows(
    List<Map<String, dynamic>> rows, {
    bool clearExistingData = false,
  }) async {
    final db = await DBManager.getDatabase(AppDatabase.fudo);

    return db.transaction((txn) async {
      if (clearExistingData) {
        await txn.delete('Menu_Items');
      }

      final savedCount = await _upsertRows(txn, rows);

      return MenuItemSyncResult(savedCount: savedCount);
    });
  }

  Future<int> _upsertRows(
    Transaction txn,
    List<Map<String, dynamic>> rows,
  ) async {
    final existingColumns = await _getExistingColumns(txn);
    var savedCount = 0;

    for (final row in rows) {
      final normalizedRow = _normalizeRow(row);
      final menuId = normalizedRow['Menu_ID'];

      if (menuId == null || menuId.toString().trim().isEmpty) {
        continue;
      }

      final insertRow = <String, dynamic>{};
      for (final entry in normalizedRow.entries) {
        if (existingColumns.contains(entry.key)) {
          insertRow[entry.key] = entry.value;
        }
      }

      if (insertRow.isEmpty) {
        continue;
      }

      await txn.insert(
        'Menu_Items',
        insertRow,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      savedCount++;
    }

    return savedCount;
  }

  Future<Set<String>> _getExistingColumns(Transaction txn) async {
    final schema = await txn.rawQuery('PRAGMA table_info(Menu_Items)');
    return schema
        .map((column) => column['name']?.toString())
        .whereType<String>()
        .toSet();
  }

  Map<String, dynamic> _normalizeRow(Map<String, dynamic> row) {
    final normalizedRow = <String, dynamic>{};

    for (final column in MenuItemPayload.columns) {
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

class MenuItemPayload {
  static const columns = {
    'Cat_Code',
    'Cat_Lv2_Code',
    'Cat_Lv3_Code',
    'Menu_ID',
    'Menu_Name',
    'Menu_Long_Name',
    'Menu_Type',
    'Menu_Price',
    'Color_Code',
    'Tax_Group_Code',
    'Menu_Image',
    'Menu_Lang_ID',
    'Menu_Cost',
    'Display_Order_ID',
    'Delivery_Price',
    'TakeAway_Price',
    'Dine',
    'TakeAway',
    'Delivery',
  };

  static List<Map<String, dynamic>> rowsFromJson(dynamic json) {
    final root = _unwrapRoot(json);

    if (root is List) {
      return _asRows(root);
    }

    if (root is Map) {
      final map = Map<String, dynamic>.from(root);

      if (_looksLikeMenuItemRow(map)) {
        return [map];
      }

      for (final value in map.values) {
        final rows = _asRows(value);

        if (rows.isNotEmpty) {
          return rows;
        }

        if (value is Map) {
          final row = Map<String, dynamic>.from(value);
          if (_looksLikeMenuItemRow(row)) {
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

  static bool _looksLikeMenuItemRow(Map<String, dynamic> row) {
    return _readValue(row, 'Menu_ID') != null ||
        _readValue(row, 'Menu_Name') != null;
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

class MenuItemSyncResult {
  const MenuItemSyncResult({required this.savedCount});

  final int savedCount;
}
