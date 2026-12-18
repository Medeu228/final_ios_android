import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../models/order.dart';
import '../state/load_status.dart';
import '../state/orders_cubit.dart';
import '../state/products_cubit.dart';
import 'dashboard_screen.dart';
import 'orders_screen.dart';
import 'products_screen.dart';
import 'profile_screen.dart';
import 'routes.dart';

/// Main app after login. Creates the data cubits (they are closed again
/// on logout, when this widget leaves the tree).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) =>
              ProductsCubit(context.read<SellerRepository>())..load(),
        ),
        BlocProvider(
          create: (context) => OrdersCubit(context.read<SellerRepository>())
            ..load()
            ..startAutoRefresh(),
        ),
      ],
      child: const _ShellView(),
    );
  }
}

class _ShellView extends StatefulWidget {
  const _ShellView();

  @override
  State<_ShellView> createState() => _ShellViewState();
}

class _ShellViewState extends State<_ShellView> {
  int _index = 0;
  final _ordersFilter = ValueNotifier<OrderStatus?>(null);
  Set<int>? _knownOrderIds; // null until the first successful load

  @override
  void dispose() {
    _ordersFilter.dispose();
    super.dispose();
  }

  void _selectTab(int index) => setState(() => _index = index);

  void _showOrders(OrderStatus? filter) {
    _ordersFilter.value = filter;
    _selectTab(2);
  }

  /// Auto-refresh found an order we have not seen -> tell the seller.
  void _onOrdersChanged(BuildContext context, OrdersState state) {
    if (state.status != LoadStatus.success) return;
    final ids = {for (final o in state.orders) o.id};
    final known = _knownOrderIds;
    _knownOrderIds = ids;
    if (known == null) return;

    final fresh = state.orders.where((o) => !known.contains(o.id)).toList();
    if (fresh.isEmpty) return;

    context.read<ProductsCubit>().load(); // stock went down after the sale
    final order = fresh.first;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            fresh.length == 1
                ? 'New order #${order.id} from ${order.buyerName}'
                : '${fresh.length} new orders',
          ),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              if (context.mounted) openOrder(context, order.id);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final newOrders = context.select(
      (OrdersCubit cubit) => cubit.state.count(OrderStatus.pending),
    );

    return BlocListener<OrdersCubit, OrdersState>(
      listenWhen: (previous, current) =>
          !identical(previous.orders, current.orders),
      listener: _onOrdersChanged,
      child: Scaffold(
        // IndexedStack keeps every tab alive (scroll position, filters)
        body: IndexedStack(
          index: _index,
          children: [
            DashboardScreen(onShowOrders: _showOrders),
            const ProductsScreen(),
            OrdersScreen(filter: _ordersFilter),
            const ProfileScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _selectTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard),
              label: 'Dashboard',
            ),
            const NavigationDestination(
              icon: Icon(Icons.sell_outlined),
              selectedIcon: Icon(Icons.sell),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: newOrders > 0,
                label: Text('$newOrders'),
                child: const Icon(Icons.receipt_long_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: newOrders > 0,
                label: Text('$newOrders'),
                child: const Icon(Icons.receipt_long),
              ),
              label: 'Orders',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
