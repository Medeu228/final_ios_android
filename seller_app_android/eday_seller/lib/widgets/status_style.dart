import 'package:flutter/material.dart';

import '../models/order.dart';

/// Color + icon for every order status (UI only, the model stays pure Dart).
extension OrderStatusStyle on OrderStatus {
  Color get color => switch (this) {
    OrderStatus.pending => const Color(0xFF1E66F5),
    OrderStatus.processing => const Color(0xFFE67E00),
    OrderStatus.shipped => const Color(0xFF7C3AED),
    OrderStatus.delivered => const Color(0xFF16A34A),
    OrderStatus.cancelled => const Color(0xFFDC2626),
  };

  IconData get icon => switch (this) {
    OrderStatus.pending => Icons.fiber_new_outlined,
    OrderStatus.processing => Icons.inventory_2_outlined,
    OrderStatus.shipped => Icons.local_shipping_outlined,
    OrderStatus.delivered => Icons.check_circle_outline,
    OrderStatus.cancelled => Icons.cancel_outlined,
  };
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.dense = false});

  final OrderStatus status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: dense ? 14 : 16, color: status.color),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              color: status.color,
              fontWeight: FontWeight.w700,
              fontSize: dense ? 12 : 13,
            ),
          ),
        ],
      ),
    );
  }
}
