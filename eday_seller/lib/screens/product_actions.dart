import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../models/product.dart';
import '../state/products_cubit.dart';

/// Confirm dialog + delete. Returns true if the product was removed/hidden.
Future<bool> confirmDeleteProduct(BuildContext context, Product product) async {
  final cubit = context.read<ProductsCubit>();
  final messenger = ScaffoldMessenger.of(context);

  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: const Text('Delete product?'),
      content: Text(
        '"${product.title}" will disappear from the catalog. '
        'If somebody already ordered it, it is hidden (stock 0) instead, '
        'so old orders stay correct.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true) return false;

  try {
    final hidden = await cubit.delete(product);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          hidden
              ? '"${product.title}" is in orders, so it was hidden (stock 0)'
              : '"${product.title}" deleted',
        ),
      ),
    );
    return true;
  } on ApiException catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(e.message), backgroundColor: Colors.red.shade700),
    );
    return false;
  }
}
