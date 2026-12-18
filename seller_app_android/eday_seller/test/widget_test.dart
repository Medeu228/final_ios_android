// Replaces the counter test from `flutter create`.
// Pure logic tests (no server, no phone):  flutter test
import 'package:flutter_test/flutter_test.dart';

import 'package:eday_seller/models/order.dart';
import 'package:eday_seller/models/product.dart';
import 'package:eday_seller/models/seller_stats.dart';
import 'package:eday_seller/utils/formatters.dart';

Product _product(int id, int stock, {String title = 'P'}) => Product.fromJson({
  'id': id,
  'title': '$title$id',
  'price': '1000.00', // NUMERIC arrives as a string from node-pg
  'stock': stock,
  'category': 'Electronics',
  'image_url': '',
  'created_at': '2026-12-01T10:00:00.000Z',
});

Order _order(int id, String status, List<Map<String, dynamic>> items) =>
    Order.fromJson({
      'id': id,
      'status': status,
      'total': '9999.00',
      'address': 'Almaty',
      'phone': '+7 700 000 00 00',
      'buyer_name': 'Buyer',
      'created_at': '2026-12-01T10:00:00.000Z',
      'updated_at': '2026-12-01T10:00:00.000Z',
      'items': items,
    });

void main() {
  test('Product.fromJson reads NUMERIC strings', () {
    final p = _product(1, 2);
    expect(p.price, 1000.0);
    expect(p.isLowStock, true);
    expect(p.isOutOfStock, false);
  });

  test('OrderStatus maps "new" and the workflow', () {
    expect(OrderStatus.fromApi('new'), OrderStatus.pending);
    expect(OrderStatus.pending.nextSteps,
        [OrderStatus.processing, OrderStatus.cancelled]);
    expect(OrderStatus.delivered.isFinal, true);
  });

  test('SellerStats counts only my items and skips cancelled orders', () {
    final products = [_product(1, 0), _product(2, 10)];
    final orders = [
      _order(1, 'new', [
        {'product_id': 1, 'title': 'P1', 'price': 1000, 'quantity': 2},
        {'product_id': 99, 'title': 'Other', 'price': 5000, 'quantity': 1},
      ]),
      _order(2, 'cancelled', [
        {'product_id': 2, 'title': 'P2', 'price': 1000, 'quantity': 5},
      ]),
    ];
    final stats = SellerStats.from(products, orders);
    expect(stats.revenue, 2000);
    expect(stats.unitsSold, 2);
    expect(stats.count(OrderStatus.pending), 1);
    expect(stats.outOfStock, 1);
    expect(stats.needRestock.first.id, 1);
    expect(orders.first.myTotal({1, 2}), 2000);
  });

  test('formatPrice', () {
    expect(formatPrice(14990), '14 990 ₸');
    expect(formatPrice(1299.5), '1 299.50 ₸');
  });
}
