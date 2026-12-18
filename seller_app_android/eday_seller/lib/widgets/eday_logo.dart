import 'package:flutter/material.dart';

/// Colored "eday" word + a small "Seller" label.
class EdayLogo extends StatelessWidget {
  const EdayLogo({super.key, this.size = 28, this.showSellerTag = true});

  final double size;
  final bool showSellerTag;

  static const _letters = [
    ('e', Color(0xFFE53238)),
    ('d', Color(0xFF0064D2)),
    ('a', Color(0xFFF5AF02)),
    ('y', Color(0xFF86B817)),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            children: [
              for (final (letter, color) in _letters)
                TextSpan(
                  text: letter,
                  style: TextStyle(color: color),
                ),
            ],
          ),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            letterSpacing: -1,
            height: 1,
          ),
        ),
        if (showSellerTag) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Seller',
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
