import 'package:flutter/foundation.dart';
import '../data/order_repository.dart';
import '../models/order.dart';

class OrderProvider extends ChangeNotifier {
  OrderProvider(this._repository);
  final OrderRepository _repository;
  List<Order> _orders = const [];

  final Map<String, Order> _serverOrders = {};
  bool _isLoading = false;
  Object? _error;
  List<Order> get orders => List.unmodifiable(_orders);
  bool get isLoading => _isLoading;
  Object? get error => _error;

  List<Order> get openTableOrders => List.unmodifiable(
    _orders.where(
      (order) => order.type == 'Table' && order.status == OrderStatus.open,
    ),
  );

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _orders = await _loadOrders();
    } catch (error, stackTrace) {
      debugPrint('ORDER-LOAD: Could not load orders: $error\n$stackTrace');
      _error = error;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Local orders plus the open orders kept in memory for the server.
  Future<List<Order>> _loadOrders() async {
    final localOrders = await _repository.getAll();
    if (_serverOrders.isEmpty) return localOrders;
    final serverBillNos = _serverOrders.keys.toSet();
    return [
      ..._serverOrders.values.toList().reversed,
      ...localOrders.where((order) => !serverBillNos.contains(order.billNo)),
    ];
  }

  Order? _serverOrderByRefNo(String refNo) {
    final key = refNo.trim().toLowerCase();
    for (final order in _serverOrders.values.toList().reversed) {
      if (order.status == OrderStatus.open &&
          order.refNo.trim().toLowerCase() == key) {
        return order;
      }
    }
    return null;
  }

  Future<Order?> getTableOrder(String tableNumber) async {
    final order =
        _serverOrderByRefNo(tableNumber) ??
        await _repository.getByRefNo(tableNumber.trim());
    if (order == null ||
        order.type != 'Table' ||
        order.status != OrderStatus.open) {
      return null;
    }
    return order;
  }

  Future<Order> createOrder({
    required String posId,
    required String type,
    required List<OrderItem> items,
    String? tableNumber,
    String? customerName,
    String? customerPhone,
    String? deliveryAddress,
    String? deliveryArea,
    String? orderNote,
    String? waiterName,
    int? pax,
  }) async {
    if (posId.trim().isEmpty) {
      throw ArgumentError.value(posId, 'posId', 'cannot be empty');
    }
    if (items.isEmpty) {
      throw ArgumentError('An order must contain at least one item.');
    }
    final order = Order(
      refNo: await _repository.createRefNo(
        type: type,
        tableNumber: tableNumber,
      ),
      type: type,
      items: List.unmodifiable(items),
      status: OrderStatus.open,
      createdAt: DateTime.now(),
      posId: posId.trim(),
      tableNumber: tableNumber,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      deliveryArea: deliveryArea,
      orderNote: orderNote,
      waiterName: waiterName,
      pax: pax ?? 1,
    );
    final savedOrder = await _repository.createOrder(order);
    if (_repository.usesServer && savedOrder.billNo != null) {
      _serverOrders[savedOrder.billNo!] = savedOrder;
    }
    _orders = [
      savedOrder,
      ..._orders.where((item) => item.refNo != savedOrder.refNo),
    ];
    notifyListeners();
    return savedOrder;
  }

  Future<String> finalizeBill(String refNo) async {
    final billNo = await _repository.assignNextBillNo(refNo);
    _orders = await _loadOrders();
    notifyListeners();
    return billNo;
  }

  Future<void> checkoutOrder(String billNo) async {
    await _repository.recordCheckout(billNo);
    _orders = await _loadOrders();
    notifyListeners();
  }

  Future<void> addItemsToOrder({
    required String billNo,
    required String refNo,
    required String type,
    required List<OrderItem> items,
    String? tableNumber,
    String? customerName,
    String? customerPhone,
    String? deliveryAddress,
    String? deliveryArea,
    String? orderNote,
    String? waiterName,
    int? pax,
  }) async {
    await _repository.addItemsToOrder(
      Order(
        billNo: billNo,
        refNo: refNo,
        type: type,
        items: List.unmodifiable(items),
        status: OrderStatus.open,
        createdAt: DateTime.now(),
        posId: '',
        tableNumber: tableNumber,
        customerName: customerName,
        customerPhone: customerPhone,
        deliveryAddress: deliveryAddress,
        deliveryArea: deliveryArea,
        orderNote: orderNote,
        waiterName: waiterName,
        pax: pax,
      ),
    );
    final serverOrder = _serverOrders[billNo];
    if (serverOrder != null) {
      _serverOrders[billNo] = serverOrder.copyWith(
        items: List.unmodifiable([...serverOrder.items, ...items]),
      );
    }
    _orders = await _loadOrders();
    notifyListeners();
  }

  Future<void> markBillOpenForAddItems(String billNo) async {
    await _repository.markBillOpenForAddItems(billNo);
  }

  Future<void> markBillAddItemsConfirmed(String billNo) async {
    await _repository.markBillAddItemsConfirmed(billNo);
  }

  Future<void> updateOrderItemQuantity({
    required String billNo,
    required String menuId,
    required int quantity,
    required String reason,
  }) async {
    await _repository.updateOrderItemQuantity(
      billNo: billNo,
      menuId: menuId,
      quantity: quantity,
      reason: reason,
    );
    _orders = await _loadOrders();
    notifyListeners();
  }

  Future<void> deleteOrder(String refNo) async {
    await _repository.delete(refNo);
    _orders = _orders.where((order) => order.refNo != refNo).toList();
    notifyListeners();
  }

  Future<Order?> getByRefNo(String refNo) async =>
      _serverOrderByRefNo(refNo) ?? await _repository.getByRefNo(refNo);

  Future<List<Map<String, Object?>>> getBillingItemRows(String billNo) =>
      _repository.getBillingItemRows(billNo);
}
