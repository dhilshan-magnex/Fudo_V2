import 'package:sqflite/sqflite.dart';
import 'package:fudo_v2/data/database/db_manager.dart';


class OrderDatabase {
  Future<Database> get database => DBManager.getDatabase(AppDatabase.fudo);
}
