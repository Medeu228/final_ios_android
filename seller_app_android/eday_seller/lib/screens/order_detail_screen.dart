import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../models/order.dart';
import '../state/orders_cubit.dart';
import '../state/products_cubit.dart';
import '../utils/formatters.dart';
import '../widgets/section_card.dart';
import '../widgets/status_style.dart';
import '../widgets/status_timeline.dart';

/// One order: status timeline, buyer contacts, items, status buttons.
/// Reads the order from OrdersCubit by id, so a status change (or an
/// auto-refresh) updates this screen immediately.
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final int orderId;

  Future<void> _changeStatus(
    BuildContext context,
    Order order,
    OrderStatus next,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final cubit = context.read<OrdersCubit>();

    if (next == OrderStatus.cancelled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.cancel_outlined),
          title: Text('Cancel order #${order.id}?'),
          content: const Text(
            'The buyer will see that the order was cancelled. '
            'This cannot be undone in the app.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep order'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Cancel order'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    try {
      await cubit.changeStatus(order, next);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Order #${order.id} is now "${next.label}". '
              'The buyer already sees it.',
            ),
          ),
        );
    } on ApiException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  void _copy(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$label copied')));
  }

  @override
  Widget build(BuildContext context) {
    final order = context.select((OrdersCubit c) => c.state.byId(orderId));
    final isUpdating = context.select(
      (OrdersCubit c) => c.state.updating.contains(orderId),
    );
    final myIds = context.select((ProductsCubit c) => c.state.productIds);

    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: Text('Order #$orderId')),
        body: const Center(child: Text('Order not found')),
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = order.myItems(myIds);
    final others = order.items.where((i) => !mine.contains(i)).toList();

    return Scaffold(
      appBar: AppBar(title: Text('Order #${order.id}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SectionCard(
            title: 'Status',
            trailing: StatusChip(status: order.status),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                StatusTimeline(status: order.status),
                const SizedBox(height: 12),
                Text(
                  'Placed ${formatDateTime(order.createdAt)} · '
                  'updated ${formatRelative(order.updatedAt)}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          SectionCard(
            title: 'Customer',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(order.buyerName),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(order.phone),
                  trailing: const Icon(Icons.copy, size: 18),
                  onTap: () => _copy(context, 'Phone', order.phone),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(order.address),
                  trailing: const Icon(Icons.copy, size: 18),
                  onTap: () => _copy(context, 'Address', order.address),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          SectionCard(
            title: 'Your items',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in mine) _ItemRow(item: item),
                if (others.isNotEmpty) ...[
                  const Divider(height: 24),
                  Text(
                    'Other sellers in this order',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  for (final item in others) _ItemRow(item: item, muted: true),
                ],
                const Divider(height: 24),
                Row(
                  children: [
                    const Text('Your total'),
                    const Spacer(),
                    Text(
                      formatPrice(order.myTotal(myIds)),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (others.isNotEmpty)
                  Text(
                    'Whole order: ${formatPrice(order.total)}',
                    textAlign: TextAlign.end,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: order.status.isFinal
          ? null
          : order.status.waitsForBuyer
          ? SafeArea(
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: OrderStatus.shipped.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.hourglass_top, color: OrderStatus.shipped.color),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'On the way. The buyer confirms delivery in the '
                        'eday app when the parcel arrives.',
                      ),
                    ),
                  ],
                ),
              ),
            )
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: isUpdating
                    ? const SizedBox(
                        height: 52,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Row(
                        children: [
                          for (final next in order.status.nextSteps) ...[
                            if (next != order.status.nextSteps.first)
                              const SizedBox(width: 12),
                            Expanded(
                              flex: next == OrderStatus.cancelled ? 2 : 3,
                              child: SizedBox(
                                height: 52,
                                child: next == OrderStatus.cancelled
                                    ? OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red.shade700,
                                        ),
                                        onPressed: () =>
                                            _changeStatus(context, order, next),
                                        child: Text(next.actionLabel),
                                      )
                                    : FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: next.color,
                                        ),
                                        onPressed: () =>
                                            _changeStatus(context, order, next),
                                        icon: Icon(next.icon),
                                        label: Text(next.actionLabel),
                                      ),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, this.muted = false});

  final OrderItem item;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color = muted ? Theme.of(context).colorScheme.outline : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(fontWeight: FontWeight.w600, color: color),
                ),
                Text(
                  '${item.quantity} × ${formatPrice(item.price)}',
                  style: TextStyle(
                    color:
                        color ?? Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            formatPrice(item.lineTotal),
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}
