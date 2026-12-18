import 'order.dart';
import 'product.dart';

/// Numbers for the dashboard, calculated on the phone from the seller's
/// products and orders (no extra server endpoint needed).
class SellerStats {
  final double revenue; // my items in all orders except cancelled
  final int unitsSold;
  final int totalOrders;
  final Map<OrderStatus, int> ordersByStatus;
  final int totalProducts;
  final int inStock;
  final int outOfStock;
  final List<Product> needRestock; // low or zero stock, lowest first
  final List<MapEntry<String, int>> bestSellers; // title -> units

  const SellerStats({
    required this.revenue,
    required this.unitsSold,
    required this.totalOrders,
    required this.ordersByStatus,
    required this.totalProducts,
    required this.inStock,
    required this.outOfStock,
    required this.needRestock,
    required this.bestSellers,
  });

  int count(OrderStatus status) => ordersByStatus[status] ?? 0;

  int get waitingForAction =>
      count(OrderStatus.pending) + count(OrderStatus.processing);

  factory SellerStats.from(List<Product> products, List<Order> orders) {
    final myIds = {for (final p in products) p.id};

    var revenue = 0.0;
    var units = 0;
    final byStatus = {for (final s in OrderStatus.values) s: 0};
    final soldByTitle = <String, int>{};

    for (final order in orders) {
      byStatus[order.status] = (byStatus[order.status] ?? 0) + 1;
      if (order.status == OrderStatus.cancelled) continue;
      for (final item in order.myItems(myIds)) {
        revenue += item.lineTotal;
        units += item.quantity;
        soldByTitle[item.title] =
            (soldByTitle[item.title] ?? 0) + item.quantity;
      }
    }

    final restock =
        products.where((p) => p.isOutOfStock || p.isLowStock).toList()
          ..sort((a, b) => a.stock.compareTo(b.stock));

    final best = soldByTitle.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final outOfStock = products.where((p) => p.isOutOfStock).length;

    return SellerStats(
      revenue: revenue,
      unitsSold: units,
      totalOrders: orders.length,
      ordersByStatus: byStatus,
      totalProducts: products.length,
      inStock: products.length - outOfStock,
      outOfStock: outOfStock,
      needRestock: restock,
      bestSellers: best.take(3).toList(),
    );
  }
}
