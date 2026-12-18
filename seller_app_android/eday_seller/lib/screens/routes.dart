import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/product.dart';
import '../state/orders_cubit.dart';
import '../state/products_cubit.dart';
import 'order_detail_screen.dart';
import 'product_form_screen.dart';

/// ProductsCubit and OrdersCubit are created inside HomeShell, but pushed
/// screens are siblings of HomeShell in the Navigator, not its children.
/// So every pushed screen gets the SAME cubit instances via BlocProvider.value.
Route<T> sellerRoute<T>(BuildContext context, Widget screen) {
  final products = context.read<ProductsCubit>();
  final orders = context.read<OrdersCubit>();
  return MaterialPageRoute<T>(
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: products),
        BlocProvider.value(value: orders),
      ],
      child: screen,
    ),
  );
}

Future<void> openOrder(BuildContext context, int orderId) =>
    Navigator.of(context)
        .push(sellerRoute<void>(context, OrderDetailScreen(orderId: orderId)));

Future<void> openProductForm(BuildContext context, {Product? product}) =>
    Navigator.of(context)
        .push(sellerRoute<void>(context, ProductFormScreen(product: product)));
