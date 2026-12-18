import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/product.dart';
import '../state/load_status.dart';
import '../state/products_cubit.dart';
import '../widgets/empty_state.dart';
import '../widgets/product_tile.dart';
import 'product_actions.dart';
import 'routes.dart';

enum StockFilter {
  all('All'),
  inStock('In stock'),
  low('Low stock'),
  soldOut('Sold out');

  const StockFilter(this.label);
  final String label;

  bool matches(Product p) => switch (this) {
    all => true,
    inStock => !p.isOutOfStock,
    low => p.isLowStock,
    soldOut => p.isOutOfStock,
  };
}

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  StockFilter _filter = StockFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final error = await context.read<ProductsCubit>().load();
    if (error != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  List<Product> _visible(List<Product> all) {
    final q = _query.trim().toLowerCase();
    return all
        .where((p) => _filter.matches(p))
        .where(
          (p) =>
              q.isEmpty ||
              p.title.toLowerCase().contains(q) ||
              p.category.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProductsCubit>().state;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          state.status == LoadStatus.success
              ? 'My products (${state.products.length})'
              : 'My products',
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openProductForm(context),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add product'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search by title or category',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _searchController.clear();
                          _query = '';
                        }),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final filter in StockFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        '${filter.label} '
                        '(${state.products.where(filter.matches).length})',
                      ),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildList(state)),
        ],
      ),
    );
  }

  Widget _buildList(ProductsState state) {
    switch (state.status) {
      case LoadStatus.initial:
      case LoadStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case LoadStatus.failure:
        return EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load products',
          message: state.error,
          actionLabel: 'Try again',
          onAction: _refresh,
        );
      case LoadStatus.success:
        final visible = _visible(state.products);
        return RefreshIndicator(
          onRefresh: _refresh,
          child: visible.isEmpty
              ? EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: state.products.isEmpty
                      ? 'No products yet'
                      : 'Nothing found',
                  message: state.products.isEmpty
                      ? 'Take a photo of your first item and put it on sale.'
                      : 'Try another search or filter.',
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: visible.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final product = visible[index];
                    return ProductTile(
                      product: product,
                      onTap: () => openProductForm(context, product: product),
                      onDelete: () => confirmDeleteProduct(context, product),
                    );
                  },
                ),
        );
    }
  }
}
