import 'package:fudo_v2/core/session/session_provider.dart';
import 'package:fudo_v2/data/database/db_manager.dart';
import 'package:fudo_v2/data/sqlserver/ordercreation/billing_server.dart';
import 'package:fudo_v2/data/sqlserver/ordercreation/tableorder_server.dart';
import 'package:fudo_v2/data/sqlserver/ordercreation/updflag_server.dart';
import 'package:fudo_v2/shared/widgets/contact_form.dart';
import 'package:sqflite/sqflite.dart';
import '../../dayend/day_end_serial_service.dart';
import '../../orderdetails/order_details.dart';
import '../models/order.dart';
import 'order_database.dart';

const _headerTable = 'Tran_Header';
const _detailTable = 'Tran_Detail';
const _voidTransactionType = 'TV';
const _kotCounterTable = 'Server_Kot_Counter';

class OrderRepository {
  OrderRepository(
    this._database,
    this._kotService, {
    TableOrderApi? tableOrderApi,
    BillingApi? billingApi,
  }) : _tableOrderApi = tableOrderApi ?? TableOrderApi(),
       _billingApi = billingApi ?? BillingApi();
  final OrderDatabase _database;
  final KotService _kotService;
  final TableOrderApi _tableOrderApi;
  final BillingApi _billingApi;

  bool get usesServer => DataSourceManager.getDataSource() == DataSource.api;
  final _dayEndSerialService = DayEndSerialService();

  Future<String> createRefNo({
    required String type,
    String? tableNumber,
  }) async {
    if (type == 'Table' &&
        tableNumber != null &&
        tableNumber.trim().isNotEmpty) {
      return tableNumber.trim();
    }

    final prefix = _refType(type);
    final db = await _database.database;
    final result = await db.rawQuery(
      '''
      SELECT COALESCE(MAX(CAST(SUBSTR(Ref_No, 3) AS INTEGER)), 0) + 1
      AS next_ref_no
      FROM Tran_Header
      WHERE Ref_Type = ? AND Ref_No GLOB ?
      ''',
      [prefix, '$prefix[0-9]*'],
    );
    final sequence = (result.single['next_ref_no'] as num).toInt();
    return '$prefix${sequence.toString().padLeft(3, '0')}';
  }

  Future<String> nextBillNo() async {
    final db = await _database.database;
    return db.transaction(_nextBillNo);
  }

  Future<void> save(Order order) async {
    if (order.billNo == null) {
      throw ArgumentError('Bill number is required before saving Tran_Header.');
    }
    final customerCode = await _customerCode(order);
    final db = await _database.database;
    await db.insert(
      _headerTable,
      _headerValues(
        order,
        customerCode: customerCode,
        salesDate: order.createdAt.toIso8601String(),
        isVoided: order.status == OrderStatus.voided,
      ),
    );
  }

  Future<Order> createOrder(Order order) async {
    // Client type 2: the bill is created on the server only (unpaid).
    if (DataSourceManager.getDataSource() == DataSource.api) {
      return _createServerOrder(order);
    }

    final customerCode = await _customerCode(order);
    final salesDate = await _dayEndSerialService.addSalesDate(
      currentDate: order.createdAt,
    );
    if (salesDate == null) {
      throw StateError(
        'Cannot place an order: no sales date exists in Day_End_Serial.',
      );
    }
    final db = await _database.database;
    return db.transaction((tx) async {
      final billNo = await _nextBillNo(tx);
      final saved = order.copyWith(billNo: billNo);
      await tx.insert(
        _headerTable,
        _headerValues(
          saved,
          customerCode: customerCode,
          salesDate: salesDate,
          includeServiceChargeFlag: true,
        ),
      );
      await _kotService.saveOrderLines(
        transaction: tx,
        order: saved,
        salesDate: salesDate,
      );
      return saved;
    });
  }

  /// Creates the bill through POST
  Future<Order> _createServerOrder(Order order) async {
    final clientType = SessionProvider.currentClientType;
    final kotNo = await _nextServerKotNo(order.createdAt);
    final header = UpdFlag.newRow({
      'Ref_No': order.refNo,
      'PAX': order.pax ?? 1,
      'Counter_No': SessionProvider.currentCounterNo,
      'Cashier_Code': SessionProvider.currentUserId,
      'Customer_Code': ?await _customerCode(order),
      'Customer_Name': ?order.customerName,
      'Header_Ref': ?order.tableNumber,
      'Header_Ref1': ?order.orderNote,
    }, clientType: clientType);
    final details = order.items
        .map(
          (item) => Map<String, dynamic>.from(
            UpdFlag.newRow({
              'Menu_ID': item.id,
              'Tran_Description': item.name,
              'Tran_Qty': item.quantity,
              'Unit_Price': item.unitPrice,
              'Tran_Amount': item.subtotal,
              'KOT_No': kotNo,
              'Ref_No': order.refNo,
              'Waiter_Code': ?order.waiterName,
            }, clientType: clientType),
          ),
        )
        .toList();

    final result = await _tableOrderApi.createBill(
      header: Map<String, dynamic>.from(header),
      details: details,
      refType: _refType(order.type),
    );
    return order.copyWith(billNo: result.billNo.toString());
  }

  /// Saves additional items to an existing bill and updates its total.
  Future<void> addItemsToOrder(Order order) async {
    if (order.billNo == null) {
      throw ArgumentError('Bill number is required before adding items.');
    }
    if (order.items.isEmpty) {
      throw ArgumentError('At least one item must be added to an order.');
    }
    if (usesServer) return _addItemsToServerOrder(order);

    final db = await _database.database;
    await db.transaction((tx) async {
      final headerRows = await tx.query(
        'Tran_Header',
        columns: const ['Sales_Date'],
        where: 'Bill_No = ?',
        whereArgs: [int.parse(order.billNo!)],
        limit: 1,
      );
      if (headerRows.isEmpty) {
        throw StateError('Bill ${order.billNo} was not found.');
      }

      final salesDate = headerRows.single['Sales_Date'] as String?;
      if (salesDate == null || salesDate.isEmpty) {
        throw StateError('Bill ${order.billNo} has no sales date.');
      }

      await _kotService.saveOrderLines(
        transaction: tx,
        order: order,
        salesDate: salesDate,
      );
      await tx.update(
        _detailTable,
        {'Bill_Status': 0, 'Cashier_Code': null},
        where: 'Bill_No = ?',
        whereArgs: [int.parse(order.billNo!)],
      );
      await tx.rawUpdate(
        '''
          UPDATE Tran_Header
          SET Bill_Value = COALESCE(Bill_Value, 0) + ?
          WHERE Bill_No = ?
        ''',
        [order.subtotal, int.parse(order.billNo!)],
      );
    });
  }

  //Client type =2 KOT NO
  Future<void> _addItemsToServerOrder(Order order) async {
    final refType = _refType(order.type);
    if (!BillingApi.updatableRefTypes.contains(refType)) {
      throw StateError(
        'Items can only be added to Table orders on the server '
        '(this bill is $refType).',
      );
    }

    final billNo = int.parse(order.billNo!);
    final bill = await _billingApi.getBill(billNo);
    final rawDetails = bill['details'];
    final existingDetails = rawDetails is List
        ? rawDetails
              .whereType<Map>()
              .map(
                (row) => Map<String, dynamic>.from(
                  UpdFlag.databaseValues(Map<String, Object?>.from(row)),
                ),
              )
              .toList()
        : <Map<String, dynamic>>[];

    // Same as client type 1: added items go to the kitchen as a new KOT,
    // taking the next running number for the day.
    final kotNo = await _nextServerKotNo(order.createdAt);

    final newDetails = order.items
        .map(
          (item) => <String, dynamic>{
            'Menu_ID': item.id,
            'Tran_Description': item.name,
            'Tran_Qty': item.quantity,
            'Unit_Price': item.unitPrice,
            'Tran_Amount': item.subtotal,
            'KOT_No': kotNo,
            'Ref_No': order.refNo,
            'Waiter_Code': ?order.waiterName,
          },
        )
        .toList();

    await _billingApi.updateBill(
      billNo: billNo,
      header: {'Ref_Type': refType, 'PAX': ?order.pax},
      details: [...existingDetails, ...newDetails],
    );
  }

  /// Client type 2: next KOT number for the day, used for new orders and for
  /// items added to an order.
  Future<int> _nextServerKotNo(DateTime date) async {
    final db = await _database.database;
    return db.transaction((tx) async {
      await tx.execute(
        'CREATE TABLE IF NOT EXISTS $_kotCounterTable '
        '(Kot_Date TEXT PRIMARY KEY, Last_Kot_No INTEGER NOT NULL)',
      );
      final day = _dateOnly(date);
      final rows = await tx.query(
        _kotCounterTable,
        columns: const ['Last_Kot_No'],
        where: 'Kot_Date = ?',
        whereArgs: [day],
        limit: 1,
      );
      final next = rows.isEmpty
          ? 1
          : (rows.single['Last_Kot_No'] as num).toInt() + 1;
      await tx.insert(_kotCounterTable, {
        'Kot_Date': day,
        'Last_Kot_No': next,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return next;
    });
  }

  /// Marks every detail row for a bill as open for additional items.
  Future<void> markBillOpenForAddItems(String billNo) async {
    if (usesServer) return;
    final db = await _database.database;
    final updatedRows = await db.update(
      _detailTable,
      {'Bill_Status': 1},
      where: 'Bill_No = ?',
      whereArgs: [int.parse(billNo)],
    );
    if (updatedRows == 0) {
      throw StateError('No detail rows found for bill $billNo.');
    }
  }

  Future<void> markBillAddItemsConfirmed(String billNo) async {
    if (usesServer) return;
    final db = await _database.database;
    await db.update(
      _detailTable,
      {'Bill_Status': 0},
      where: 'Bill_No = ?',
      whereArgs: [int.parse(billNo)],
    );
  }

  Future<void> updateOrderItemQuantity({
    required String billNo,
    required String menuId,
    required int quantity,
    required String reason,
  }) async {
    if (quantity < 1) {
      throw ArgumentError.value(quantity, 'quantity', 'must be at least 1');
    }

    final db = await _database.database;
    await db.transaction((tx) async {
      final detailRows = await tx.query(
        _detailTable,
        where: 'Bill_No = ? AND Menu_ID = ? AND Child_Line_No = 0',
        whereArgs: [int.parse(billNo), menuId],
        orderBy: 'Line_No ASC',
      );
      if (detailRows.isEmpty) {
        throw StateError('Item $menuId was not found on bill $billNo.');
      }

      final saleLine = detailRows.lastWhere(
        (row) => row['Tran_Type'] != _voidTransactionType,
        orElse: () => throw StateError(
          'No sale line was found for item $menuId on bill $billNo.',
        ),
      );

      final currentQuantity = detailRows
          .where((row) => row['Tran_Type'] != _voidTransactionType)
          .fold<int>(
            0,
            (total, row) => total + (row['Tran_Qty'] as num).toInt(),
          );

      if (quantity < currentQuantity) {
        final voidQuantity = currentQuantity - quantity;
        final saleQuantity = (saleLine['Tran_Qty'] as num).toInt();
        final remainingSaleQuantity = saleQuantity - voidQuantity;
        final unitPrice = (saleLine['Unit_Price'] as num).toDouble();
        if (remainingSaleQuantity < 1) {
          throw StateError('The item quantity cannot be reduced below 1.');
        }

        await tx.update(
          _detailTable,
          {
            'Tran_Qty': remainingSaleQuantity,
            'Tran_Amount': unitPrice * remainingSaleQuantity,
          },
          where: 'Bill_No = ? AND Line_No = ?',
          whereArgs: [int.parse(billNo), saleLine['Line_No']],
        );

        final nextLineRows = await tx.rawQuery(
          '''
            SELECT COALESCE(MAX(Line_No), 0) + 1 AS next_line_no
            FROM $_detailTable
            WHERE Bill_No = ? AND Counter_No = ?
          ''',
          [int.parse(billNo), SessionProvider.currentCounterNo],
        );
        final now = DateTime.now();
        final voidLine = Map<String, Object?>.from(saleLine)
          ..['Line_No'] = (nextLineRows.single['next_line_no'] as num).toInt()
          ..['Child_Line_No'] = 0
          ..['Tran_Type'] = _voidTransactionType
          ..['Tran_Qty'] = voidQuantity
          ..['Unit_Price'] = 0
          ..['Tran_Amount'] = 0
          ..['Tran_Ref'] = reason
          ..['User_Id'] = SessionProvider.currentUserId
          ..['Bill_Date'] = _dateOnly(now)
          ..['Tran_Time'] = _timeOnly(now)
          ..['Bill_Status'] = 0
          ..remove('id');
        await tx.insert(_detailTable, voidLine);
      } else if (quantity > currentQuantity) {
        final additionalQuantity = quantity - currentQuantity;
        final saleQuantity = (saleLine['Tran_Qty'] as num).toInt();
        final unitPrice = (saleLine['Unit_Price'] as num).toDouble();
        await tx.update(
          _detailTable,
          {
            'Tran_Qty': saleQuantity + additionalQuantity,
            'Tran_Amount': unitPrice * (saleQuantity + additionalQuantity),
            'Tran_Ref': reason,
          },
          where: 'Bill_No = ? AND Line_No = ?',
          whereArgs: [int.parse(billNo), saleLine['Line_No']],
        );
      }

      await tx.rawUpdate(
        '''
          UPDATE Tran_Header
          SET Bill_Value = (
            SELECT COALESCE(SUM(
              CASE
                WHEN Tran_Type = 'TV' THEN 0
                ELSE Tran_Amount
              END
            ), 0)
            FROM Tran_Detail
            WHERE Bill_No = Tran_Header.Bill_No AND Child_Line_No = 0
          )
          WHERE Bill_No = ?
        ''',
        [int.parse(billNo)],
      );
    });
  }

  Future<List<Order>> getAll() async {
    final db = await _database.database;
    final rows = await db.query(
      _headerTable,
      where: 'COALESCE(Recall_Bill_Flag, 0) = 0',
      orderBy: 'Bill_No DESC',
    );
    return Future.wait(rows.map((row) => _loadOrder(db, row)));
  }

  Future<Order?> getByRefNo(String refNo) async {
    final db = await _database.database;
    final rows = await db.query(
      _headerTable,
      where: 'Ref_No = ?',
      whereArgs: [refNo],
      orderBy: 'Bill_No DESC',
    );
    for (final row in rows) {
      final order = await _loadOrder(db, row);
      if (order.status == OrderStatus.open) return order;
    }
    return null;
  }

  Future<List<Map<String, Object?>>> getBillingItemRows(String billNo) async {
    if (usesServer) return _getServerBillingItemRows(billNo);
    final db = await _database.database;
    return db.query(
      _detailTable,
      where: 'Bill_No = ? AND Child_Line_No = 0',
      whereArgs: [int.parse(billNo)],
      orderBy: 'Line_No ASC',
    );
  }

  /// Client type 2: loads the bill.
  Future<List<Map<String, Object?>>> _getServerBillingItemRows(
    String billNo,
  ) async {
    final bill = await _billingApi.getBill(int.parse(billNo));
    final details = bill['details'];
    if (details is! List) return const [];

    int? asInt(Object? value) =>
        value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');

    final rows = details
        .whereType<Map>()
        .map((row) => UpdFlag.databaseValues(Map<String, Object?>.from(row)))
        .where((row) => (asInt(row['Child_Line_No']) ?? 0) == 0)
        .toList();
    rows.sort(
      (a, b) => (asInt(a['Line_No']) ?? 0).compareTo(asInt(b['Line_No']) ?? 0),
    );
    return rows;
  }

  Future<void> delete(String refNo) async {
    final db = await _database.database;
    await db.delete('Tran_Header', where: 'Ref_No = ?', whereArgs: [refNo]);
  }

  Future<String> assignNextBillNo(String refNo) async {
    final order = await getByRefNo(refNo);
    if (order == null) throw StateError('Order $refNo was not found.');
    if (order.billNo != null) return order.billNo!;
    throw StateError('Legacy Tran_Header order $refNo has no Bill_No.');
  }

  Future<void> recordCheckout(String billNo) async {
    final db = await _database.database;
    final updatedRows = await db.update(
      _detailTable,
      {'Cashier_Code': SessionProvider.currentUserId},
      where: 'Bill_No = ?',
      whereArgs: [int.parse(billNo)],
    );
    if (updatedRows == 0) {
      throw StateError('No transaction details were found for bill $billNo.');
    }
  }

  String _refType(String type) => switch (type) {
    'Delivery' => 'DL',
    'Table' => 'TO',
    'Take Away' => 'TA',
    'Dine In' => 'QS',
    _ => 'OR',
  };

  String _orderType(String refType) => switch (refType) {
    'DL' => 'Delivery',
    'TO' => 'Table',
    'TA' => 'Take Away',
    'QS' => 'Dine In',
    _ => 'Order',
  };

  /// Customer_Code of the order's saved customer, matched by phone and then
  /// by name. Null for walk-in orders with no saved customer.
  Future<String?> _customerCode(Order order) => CustomerContact.findCode(
    phone: order.customerPhone,
    name: order.customerName,
  );

  Future<String> _nextBillNo(DatabaseExecutor database) async {
    final result = await database.rawQuery(
      'SELECT COALESCE(MAX(Bill_No), 0) + 1 AS next_bill_no FROM $_headerTable',
    );
    return (result.single['next_bill_no'] as num).toInt().toString();
  }

  Map<String, Object?> _headerValues(
    Order order, {
    required String? customerCode,
    required String salesDate,
    bool isVoided = false,
    bool includeServiceChargeFlag = false,
  }) => {
    'Bill_No': int.parse(order.billNo!),
    'Ref_No': order.refNo,
    'Ref_Type': _refType(order.type),
    'Counter_No': SessionProvider.currentCounterNo,
    'Customer_Code': customerCode,
    'Customer_Name': order.customerName,
    'PAX': order.pax ?? 1,
    'Taxable': 0,
    'Header_Ref': order.tableNumber,
    'Header_Ref1': order.orderNote,
    'Bill_Date': _dateOnly(order.createdAt),
    'Bill_Time': _timeOnly(order.createdAt),
    'Sales_Date': salesDate,
    'Bill_Value': order.subtotal,
    'Print_Count': 0,
    'Tax_Total': 0,
    'Service_Charge': 0,
    'Recall_Bill_Flag': isVoided ? 1 : 0,
    if (includeServiceChargeFlag) 'SC_Included': 0,
  };

  String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _timeOnly(DateTime date) =>
      '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';

  Future<Order> _loadOrder(
    DatabaseExecutor database,
    Map<String, Object?> row,
  ) async {
    final billNo = (row['Bill_No'] as num).toInt();
    final detailRows = await database.query(
      _detailTable,
      where: 'Bill_No = ? AND Child_Line_No = 0 AND Tran_Type != ?',
      whereArgs: [billNo, _voidTransactionType],
      orderBy: 'Line_No ASC',
    );
    final items = <OrderItem>[];
    for (final detail in detailRows) {
      final lineNo = (detail['Line_No'] as num).toInt();
      final noteRows = await database.query(
        _detailTable,
        columns: const ['Tran_Description'],
        where: 'Bill_No = ? AND Child_Line_No = ?',
        whereArgs: [billNo, lineNo],
        orderBy: 'Line_No ASC',
      );
      items.add(
        OrderItem(
          id: detail['Menu_ID']?.toString() ?? '',
          name: detail['Tran_Description']?.toString() ?? '',
          quantity: (detail['Tran_Qty'] as num?)?.toInt() ?? 0,
          unitPrice: (detail['Unit_Price'] as num?)?.toDouble() ?? 0,
          note: noteRows
              .map((note) => note['Tran_Description']?.toString() ?? '')
              .where((note) => note.isNotEmpty)
              .join('\n'),
        ),
      );
    }

    return Order(
      refNo: row['Ref_No'] as String? ?? 'LEGACY-${row['Bill_No']}',
      billNo: billNo.toString(),
      type: _orderType(row['Ref_Type'] as String? ?? ''),
      items: List.unmodifiable(items),
      status: (row['Recall_Bill_Flag'] as num?)?.toInt() == 1
          ? OrderStatus.voided
          : detailRows.isNotEmpty &&
                detailRows.every(
                  (detail) =>
                      detail['Cashier_Code']?.toString().isNotEmpty ?? false,
                )
          ? OrderStatus.paid
          : OrderStatus.open,
      createdAt:
          DateTime.tryParse(row['Bill_Date'] as String? ?? '') ??
          DateTime.now(),
      posId: row['Counter_No'] as String? ?? '',
      tableNumber:
          row['Header_Ref']?.toString() ??
          (_orderType(row['Ref_Type'] as String? ?? '') == 'Table'
              ? row['Ref_No'] as String?
              : null),
      customerName: row['Customer_Name'] as String?,
      orderNote: row['Header_Ref1'] as String?,
      waiterName: detailRows.isEmpty
          ? null
          : detailRows.first['Waiter_Code'] as String?,
      pax: row['PAX'] as int?,
    );
  }
}
