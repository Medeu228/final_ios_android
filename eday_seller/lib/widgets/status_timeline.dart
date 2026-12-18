import 'package:flutter/material.dart';

import '../models/order.dart';
import 'status_style.dart';

/// New -> Processing -> Shipped -> Delivered, with the passed steps colored.
/// A cancelled order shows one red line instead.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.status});

  final OrderStatus status;

  static const _steps = [
    OrderStatus.pending,
    OrderStatus.processing,
    OrderStatus.shipped,
    OrderStatus.delivered,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (status == OrderStatus.cancelled) {
      return Row(
        children: [
          Icon(status.icon, color: status.color),
          const SizedBox(width: 8),
          Text(
            'This order was cancelled',
            style: TextStyle(color: status.color, fontWeight: FontWeight.w700),
          ),
        ],
      );
    }

    final current = _steps.indexOf(status);
    return Row(
      children: [
        for (var i = 0; i < _steps.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: i <= current
                      ? _steps[i].color
                      : scheme.surfaceContainerHighest,
                  child: Icon(
                    _steps[i].icon,
                    size: 18,
                    color: i <= current ? Colors.white : scheme.outline,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _steps[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: i == current
                        ? FontWeight.w800
                        : FontWeight.w400,
                    color: i <= current ? null : scheme.outline,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
