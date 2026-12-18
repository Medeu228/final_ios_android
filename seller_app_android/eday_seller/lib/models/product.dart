import 'package:equatable/equatable.dart';

import '../utils/json_utils.dart';

/// One of the seller's listings (row of the `products` table).
class Product extends Equatable {
  static const lowStockLimit = 3;

  final int id;
  final String title;
  final String description;
  final double price;
  final int stock;
  final String category;
  final String imageUrl;
  final DateTime createdAt;
  final bool isBlocked; // hidden from the catalog by the eday admin

  const Product({
    required this.id,
    required this.title,
    required this.description,
    required this.price,
    required this.stock,
    required this.category,
    required this.imageUrl,
    required this.createdAt,
    this.isBlocked = false,
  });

  bool get isOutOfStock => stock <= 0;
  bool get isLowStock => stock > 0 && stock <= lowStockLimit;

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    id: parseInt(json['id']),
    title: json['title'] as String? ?? 'Untitled',
    description: json['description'] as String? ?? '',
    price: parseDouble(json['price']),
    stock: parseInt(json['stock']),
    category: json['category'] as String? ?? '',
    imageUrl: json['image_url'] as String? ?? '',
    createdAt: parseDate(json['created_at']),
    isBlocked: json['is_blocked'] == true,
  );

  Product copyWith({int? stock}) => Product(
    id: id,
    title: title,
    description: description,
    price: price,
    stock: stock ?? this.stock,
    category: category,
    imageUrl: imageUrl,
    createdAt: createdAt,
    isBlocked: isBlocked,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    description,
    price,
    stock,
    category,
    imageUrl,
    createdAt,
    isBlocked,
  ];
}

/// What the product form sends to POST/PUT /api/products.
class ProductInput {
  final String title;
  final String description;
  final double price;
  final int stock;
  final String category;
  final String imageUrl;

  const ProductInput({
    required this.title,
    required this.description,
    required this.price,
    required this.stock,
    required this.category,
    this.imageUrl = '',
  });

  ProductInput withImage(String url) => ProductInput(
    title: title,
    description: description,
    price: price,
    stock: stock,
    category: category,
    imageUrl: url,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'description': description,
    'price': price,
    'stock': stock,
    'category': category,
    'image_url': imageUrl,
  };
}
