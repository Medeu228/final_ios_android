import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/order.dart';
import '../state/load_status.dart';
import '../state/orders_cubit.dart';
import '../state/products_cubit.dart';
import '../widgets/empty_state.dart';
import '../widgets/order_card.dart';
import 'routes.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key, required this.filter});

  /// Selected status (null = all). Lives in HomeShell, so the dashboard can
  /// open this tab already filtered.
  final ValueNotifier<OrderStatus?> filter;

  Future<void> _refresh(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await context.read<OrdersCubit>().load();
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<OrdersCubit>().state;
    final myIds = context.select((ProductsCubit c) => c.state.productIds);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _refresh(context),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ValueListenableBuilder<OrderStatus?>(
        valueListenable: filter,
        builder: (context, selected, _) {
          return Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('All (${state.orders.length})'),
                        selected: selected == null,
                        onSelected: (_) => filter.value = null,
                      ),
                    ),
                    for (final status in OrderStatus.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            '${status.label} (${state.count(status)})',
                          ),
                          selected: selected == status,
                          onSelected: (_) => filter.value = status,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(child: _buildList(context, state, selected, myIds)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    OrdersState state,
    OrderStatus? selected,
    Set<int> myIds,
  ) {
    switch (state.status) {
      case LoadStatus.initial:
      case LoadStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case LoadStatus.failure:
        return EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load orders',
          message: state.error,
          actionLabel: 'Try again',
          onAction: () => _refresh(context),
        );
      case LoadStatus.success:
        final visible = selected == null
            ? state.orders
            : state.orders.where((o) => o.status == selected).toList();
        return RefreshIndicator(
          onRefresh: () => _refresh(context),
          child: visible.isEmpty
              ? EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: selected == null
                      ? 'No orders yet'
                      : 'No ${selected.label.toLowerCase()} orders',
                  message:
                      'New orders from the eday app appear here '
                      'automatically.',
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: visible.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) => OrderCard(
                    order: visible[index],
                    myProductIds: myIds,
                    onTap: () => openOrder(context, visible[index].id),
                  ),
                ),
        );
    }
  }
}
