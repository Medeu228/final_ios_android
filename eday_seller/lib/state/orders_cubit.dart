import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../models/order.dart';
import 'load_status.dart';

class OrdersState extends Equatable {
  const OrdersState({
    this.status = LoadStatus.initial,
    this.orders = const [],
    this.updating = const {},
    this.error,
  });

  final LoadStatus status;
  final List<Order> orders;
  final Set<int> updating; // orders whose status is being changed right now
  final String? error;

  Order? byId(int id) {
    for (final order in orders) {
      if (order.id == id) return order;
    }
    return null;
  }

  int count(OrderStatus status) =>
      orders.where((o) => o.status == status).length;

  OrdersState copyWith({
    LoadStatus? status,
    List<Order>? orders,
    Set<int>? updating,
    String? error,
  }) => OrdersState(
    status: status ?? this.status,
    orders: orders ?? this.orders,
    updating: updating ?? this.updating,
    error: error,
  );

  @override
  List<Object?> get props => [status, orders, updating, error];
}

/// Orders with my products + status changes.
/// Refreshes itself every 15 s, so an order made on the iPhone shows up
/// on the seller's phone without touching anything.
class OrdersCubit extends Cubit<OrdersState> {
  OrdersCubit(this._repository) : super(const OrdersState());

  final SellerRepository _repository;
  Timer? _timer;
  bool _isLoading = false;

  static const autoRefreshEvery = Duration(seconds: 15);

  void startAutoRefresh() {
    _timer?.cancel();
    _timer = Timer.periodic(autoRefreshEvery, (_) => load());
  }

  /// Returns an error message, or null on success.
  Future<String?> load() async {
    if (_isLoading) return null;
    _isLoading = true;
    if (state.orders.isEmpty) emit(state.copyWith(status: LoadStatus.loading));
    try {
      final orders = await _repository.fetchOrders();
      if (!isClosed) {
        emit(state.copyWith(status: LoadStatus.success, orders: orders));
      }
      return null;
    } on ApiException catch (e) {
      if (!isClosed && state.orders.isEmpty) {
        emit(state.copyWith(status: LoadStatus.failure, error: e.message));
      }
      return e.message;
    } finally {
      _isLoading = false;
    }
  }

  /// Throws ApiException if the server refuses -> the screen shows it.
  Future<void> changeStatus(Order order, OrderStatus next) async {
    if (state.updating.contains(order.id)) return;
    emit(state.copyWith(updating: {...state.updating, order.id}));
    try {
      await _repository.updateOrderStatus(order.id, next);
      if (isClosed) return;
      emit(
        state.copyWith(
          orders: [
            for (final o in state.orders)
              o.id == order.id
                  ? o.copyWith(status: next, updatedAt: DateTime.now())
                  : o,
          ],
        ),
      );
    } finally {
      if (!isClosed) {
        emit(
          state.copyWith(updating: <int>{...state.updating}..remove(order.id)),
        );
      }
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
