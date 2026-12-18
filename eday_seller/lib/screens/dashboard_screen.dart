import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/order.dart';
import '../models/seller_stats.dart';
import '../state/auth_cubit.dart';
import '../state/load_status.dart';
import '../state/orders_cubit.dart';
import '../state/products_cubit.dart';
import '../utils/formatters.dart';
import '../widgets/eday_logo.dart';
import '../widgets/empty_state.dart';
import '../widgets/order_card.dart';
import '../widgets/product_image.dart';
import '../widgets/product_tile.dart';
import '../widgets/section_card.dart';
import '../widgets/stat_card.dart';
import '../widgets/status_style.dart';
import 'routes.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onShowOrders});

  /// Switches to the Orders tab with a status filter (null = all).
  final ValueChanged<OrderStatus?> onShowOrders;

  Future<void> _refresh(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final results = await Future.wait([
      context.read<ProductsCubit>().load(),
      context.read<OrdersCubit>().load(),
    ]);
    final error = results.whereType<String>().firstOrNull;
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsState = context.watch<ProductsCubit>().state;
    final ordersState = context.watch<OrdersCubit>().state;
    final userName = context.read<AuthCubit>().user?.name ?? 'Seller';

    final Widget body;
    if (productsState.status == LoadStatus.failure &&
        ordersState.status == LoadStatus.failure) {
      body = EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No connection',
        message: ordersState.error,
        actionLabel: 'Try again',
        onAction: () => _refresh(context),
      );
    } else if (productsState.status != LoadStatus.success &&
        ordersState.status != LoadStatus.success) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final stats = SellerStats.from(
        productsState.products,
        ordersState.orders,
      );
      body = RefreshIndicator(
        onRefresh: () => _refresh(context),
        child: _DashboardBody(
          userName: userName,
          stats: stats,
          recentOrders: ordersState.orders.take(3).toList(),
          myProductIds: productsState.productIds,
          onShowOrders: onShowOrders,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const EdayLogo(),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _refresh(context),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.userName,
    required this.stats,
    required this.recentOrders,
    required this.myProductIds,
    required this.onShowOrders,
  });

  final String userName;
  final SellerStats stats;
  final List<Order> recentOrders;
  final Set<int> myProductIds;
  final ValueChanged<OrderStatus?> onShowOrders;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Text(
          'Hello, $userName',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          'Here is how your shop is doing',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),

        if (stats.waitingForAction > 0) ...[
          Material(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              leading: Icon(
                Icons.notifications_active_outlined,
                color: scheme.onPrimaryContainer,
              ),
              title: Text(
                '${plural(stats.waitingForAction, 'order')} need your attention',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              subtitle: Text(
                '${stats.count(OrderStatus.pending)} new · '
                '${stats.count(OrderStatus.processing)} processing',
                style: TextStyle(color: scheme.onPrimaryContainer),
              ),
              trailing: Icon(
                Icons.chevron_right,
                color: scheme.onPrimaryContainer,
              ),
              onTap: () => onShowOrders(
                stats.count(OrderStatus.pending) > 0
                    ? OrderStatus.pending
                    : OrderStatus.processing,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 140,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          children: [
            StatCard(
              icon: Icons.payments_outlined,
              value: formatPrice(stats.revenue),
              label: 'Revenue',
              color: const Color(0xFF16A34A),
            ),
            StatCard(
              icon: Icons.shopping_bag_outlined,
              value: '${stats.unitsSold}',
              label: 'Units sold',
              color: const Color(0xFF7C3AED),
            ),
            StatCard(
              icon: Icons.receipt_long_outlined,
              value: '${stats.totalOrders}',
              label: 'Orders',
              color: const Color(0xFF1E66F5),
              onTap: () => onShowOrders(null),
            ),
            StatCard(
              icon: Icons.sell_outlined,
              value: '${stats.inStock}/${stats.totalProducts}',
              label: 'Products in stock',
              color: const Color(0xFFE67E00),
            ),
          ],
        ),
        const SizedBox(height: 16),

        SectionCard(
          title: 'Orders by status',
          child: Column(
            children: [
              for (final status in OrderStatus.values)
                _StatusRow(
                  status: status,
                  count: stats.count(status),
                  total: stats.totalOrders,
                  onTap: () => onShowOrders(status),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (stats.needRestock.isNotEmpty) ...[
          SectionCard(
            title: 'Need restock',
            child: Column(
              children: [
                for (final product in stats.needRestock.take(5))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ProductImage(url: product.imageUrl, size: 44),
                    title: Text(
                      product.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: StockBadge(product: product),
                    onTap: () => openProductForm(context, product: product),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (stats.bestSellers.isNotEmpty) ...[
          SectionCard(
            title: 'Best sellers',
            child: Column(
              children: [
                for (var i = 0; i < stats.bestSellers.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: scheme.secondaryContainer,
                      child: Text('${i + 1}'),
                    ),
                    title: Text(
                      stats.bestSellers[i].key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      '${stats.bestSellers[i].value} sold',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        Row(
          children: [
            Text(
              'Recent orders',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => onShowOrders(null),
              child: const Text('See all'),
            ),
          ],
        ),
        if (recentOrders.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No orders yet. They appear here as soon as a buyer orders '
              'one of your products.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          )
        else
          for (final order in recentOrders) ...[
            OrderCard(
              order: order,
              myProductIds: myProductIds,
              onTap: () => openOrder(context, order.id),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.status,
    required this.count,
    required this.total,
    required this.onTap,
  });

  final OrderStatus status;
  final int count;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(status.icon, size: 18, color: status.color),
            const SizedBox(width: 8),
            SizedBox(width: 84, child: Text(status.label)),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : count / total,
                  minHeight: 8,
                  color: status.color,
                  backgroundColor: status.color.withValues(alpha: 0.12),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 28,
              child: Text(
                '$count',
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
