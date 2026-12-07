import 'package:fudo_v2/data/database/db_manager.dart';
import 'package:fudo_v2/data/sqlserver/dayendserial_server.dart';
import 'package:sqflite/sqflite.dart';

/// Creates and retrieves end-of-day serials.
///
/// Client type 1: in the local Fudo database. A new series is added when
/// Tran_Header is empty.
/// Client type 2: on the server only. The server's billing creates the new
/// series under the same rule, so this only reads the latest one.
class DayEndSerialService {
  DayEndSerialService({this.serverApi});

  final DayEndSerialServerApi? serverApi;

  Future<String?> addSalesDate({DateTime? currentDate}) async {
    if (DataSourceManager.getDataSource() == DataSource.api) {
      return (serverApi ?? DayEndSerialServerApi()).getLatestSalesDate();
    }

    final dateKey = _salesDateKey(currentDate ?? DateTime.now());
    final database = await DBManager.getDatabase(AppDatabase.fudo);

    return database.transaction((transaction) async {
      final headerCount = await _headerCount(transaction);

      if (headerCount == 0) {
        await transaction.insert('Day_End_Serial', {
          'Sales_Date': dateKey,
        });
        return dateKey;
      }

      return _latestSalesDate(transaction);
    });
  }

  Future<int> _headerCount(DatabaseExecutor database) async {
    final rows = await database.rawQuery(
      '''
        SELECT COUNT(*) AS header_count
        FROM Tran_Header
      ''',
    );
    return (rows.single['header_count'] as num).toInt();
  }

  Future<String?> _latestSalesDate(DatabaseExecutor database) async {
    final rows = await database.rawQuery(
      '''
        SELECT MAX(Sales_Date) AS sales_date
        FROM Day_End_Serial
        WHERE Sales_Date IS NOT NULL AND trim(Sales_Date) <> ''
      ''',
    );
    return rows.single['sales_date']?.toString();
  }

  String _salesDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
