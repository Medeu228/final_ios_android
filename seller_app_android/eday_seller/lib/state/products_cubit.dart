import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../models/product.dart';
import 'load_status.dart';

class ProductsState extends Equatable {
  const ProductsState({
    this.status = LoadStatus.initial,
    this.products = const [],
    this.error,
  });

  final LoadStatus status;
  final List<Product> products;
  final String? error;

  Set<int> get productIds => {for (final p in products) p.id};

  /// Distinct categories of my products, for the form suggestions.
  List<String> get categories {
    final set = {
      for (final p in products)
        if (p.category.trim().isNotEmpty) p.category.trim(),
    };
    return set.toList()..sort();
  }

  ProductsState copyWith({
    LoadStatus? status,
    List<Product>? products,
    String? error,
  }) => ProductsState(
    status: status ?? this.status,
    products: products ?? this.products,
    error: error,
  );

  @override
  List<Object?> get props => [status, products, error];
}

/// "My products" list + create / update / delete.
class ProductsCubit extends Cubit<ProductsState> {
  ProductsCubit(this._repository) : super(const ProductsState());

  final SellerRepository _repository;
  bool _isLoading = false;

  /// Returns an error message, or null on success.
  /// If a list is already on screen, it stays there when the refresh fails.
  Future<String?> load() async {
    if (_isLoading) return null;
    _isLoading = true;
    if (state.products.isEmpty)
      emit(state.copyWith(status: LoadStatus.loading));
    try {
      final products = await _repository.fetchMyProducts();
      if (!isClosed) {
        emit(ProductsState(status: LoadStatus.success, products: products));
      }
      return null;
    } on ApiException catch (e) {
      if (!isClosed && state.products.isEmpty) {
        emit(state.copyWith(status: LoadStatus.failure, error: e.message));
      }
      return e.message;
    } finally {
      _isLoading = false;
    }
  }

  /// Uploads the photo first (if any), then creates the product.
  /// Errors are thrown as ApiException -> the form shows them.
  Future<Product> create(ProductInput input, {File? photo}) async {
    var data = input;
    if (photo != null)
      data = data.withImage(await _repository.uploadImage(photo));
    final product = await _repository.createProduct(data);
    if (!isClosed) {
      emit(
        state.copyWith(
          status: LoadStatus.success,
          products: [product, ...state.products],
        ),
      );
    }
    return product;
  }

  Future<Product> update(Product old, ProductInput input, {File? photo}) async {
    var data = input;
    if (photo != null)
      data = data.withImage(await _repository.uploadImage(photo));
    final product = await _repository.updateProduct(old.id, data);
    if (!isClosed) {
      emit(
        state.copyWith(
          products: [
            for (final p in state.products) p.id == old.id ? product : p,
          ],
        ),
      );
    }
    return product;
  }

  /// Returns true if the product was only hidden (stock = 0) because it is
  /// already part of some order.
  Future<bool> delete(Product product) async {
    final hidden = await _repository.deleteProduct(product.id);
    if (!isClosed) {
      emit(
        state.copyWith(
          products: hidden
              ? [
                  for (final p in state.products)
                    p.id == product.id ? p.copyWith(stock: 0) : p,
                ]
              : state.products.where((p) => p.id != product.id).toList(),
        ),
      );
    }
    return hidden;
  }
}
