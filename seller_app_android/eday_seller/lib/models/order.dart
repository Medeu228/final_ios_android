import 'package:equatable/equatable.dart';

import '../utils/json_utils.dart';

/// Order status. API values are the strings stored in the database.
/// ("new" is a Dart keyword, so that value is called `pending` here.)
enum OrderStatus {
  pending('new', 'New'),
  processing('processing', 'Processing'),
  shipped('shipped', 'Shipped'),
  delivered('delivered', 'Delivered'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static OrderStatus fromApi(Object? value) => OrderStatus.values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => OrderStatus.pending,
  );

  /// Allowed next steps for the SELLER (the server checks the same rules).
  /// "Delivered" is set by the buyer ("I received my order" on the iPhone),
  /// so a shipped order has no seller action left.
  List<OrderStatus> get nextSteps => switch (this) {
    pending => const [processing, cancelled],
    processing => const [shipped, cancelled],
    shipped || delivered || cancelled => const [],
  };

  /// Nothing will change any more.
  bool get isFinal => this == delivered || this == cancelled;

  /// Shipped: waiting for the buyer to confirm delivery.
  bool get waitsForBuyer => this == shipped;

  /// "New" and "Processing" orders wait for the seller.
  bool get needsAction => this == pending || this == processing;

  /// Text on the button that moves an order INTO this status.
  String get actionLabel => switch (this) {
    pending => 'Reopen',
    processing => 'Start processing',
    shipped => 'Mark as shipped',
    delivered => 'Mark as delivered',
    cancelled => 'Cancel order',
  };
}

/// One line of an order (copy of title/price at the moment of purchase).
class OrderItem extends Equatable {
  final int productId;
  final String title;
  final double price;
  final int quantity;

  const OrderItem({
    required this.productId,
    required this.title,
    required this.price,
    required this.quantity,
  });

  double get lineTotal => price * quantity;

  factory OrderItem.fromJson(Map<String, dynamic> json) => OrderItem(
    productId: parseInt(json['product_id']),
    title: json['title'] as String? ?? '',
    price: parseDouble(json['price']),
    quantity: parseInt(json['quantity']),
  );

  @override
  List<Object?> get props => [productId, title, price, quantity];
}

/// An order that contains at least one of the seller's products.
class Order extends Equatable {
  final int id;
  final OrderStatus status;
  final double total; // whole order (may include other sellers' items)
  final String address;
  final String phone;
  final String buyerName;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<OrderItem> items;

  const Order({
    required this.id,
    required this.status,
    required this.total,
    required this.address,
    required this.phone,
    required this.buyerName,
    required this.createdAt,
    required this.updatedAt,
    required this.items,
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return Order(
      id: parseInt(json['id']),
      status: OrderStatus.fromApi(json['status']),
      total: parseDouble(json['total']),
      address: json['address'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      buyerName: json['buyer_name'] as String? ?? 'Buyer',
      createdAt: parseDate(json['created_at']),
      updatedAt: parseDate(json['updated_at']),
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(OrderItem.fromJson)
                .toList()
          : const [],
    );
  }

  /// Items that belong to this seller. If the product list is not loaded
  /// yet (empty set), every item is shown.
  List<OrderItem> myItems(Set<int> myProductIds) => myProductIds.isEmpty
      ? items
      : items.where((i) => myProductIds.contains(i.productId)).toList();

  double myTotal(Set<int> myProductIds) =>
      myItems(myProductIds).fold(0, (sum, i) => sum + i.lineTotal);

  int myUnits(Set<int> myProductIds) =>
      myItems(myProductIds).fold(0, (sum, i) => sum + i.quantity);

  Order copyWith({OrderStatus? status, DateTime? updatedAt}) => Order(
    id: id,
    status: status ?? this.status,
    total: total,
    address: address,
    phone: phone,
    buyerName: buyerName,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    items: items,
  );

  @override
  List<Object?> get props => [
    id,
    status,
    total,
    address,
    phone,
    buyerName,
    createdAt,
    updatedAt,
    items,
  ];
}
