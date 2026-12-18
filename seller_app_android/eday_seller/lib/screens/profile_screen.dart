import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../state/auth_cubit.dart';
import '../state/orders_cubit.dart';
import '../state/products_cubit.dart';
import '../widgets/eday_logo.dart';
import '../widgets/server_settings_sheet.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _changeServer(BuildContext context) async {
    final products = context.read<ProductsCubit>();
    final orders = context.read<OrdersCubit>();
    final changed = await openServerSettings(context);
    if (changed) {
      // same token, new address -> reload everything
      products.load();
      orders.load();
    }
  }

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can log in again with the same email.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok == true) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select((AuthCubit c) => c.user);
    final productCount = context.select(
      (ProductsCubit c) => c.state.products.length,
    );
    final orderCount = context.select((OrdersCubit c) => c.state.orders.length);
    final scheme = Theme.of(context).colorScheme;
    final name = user?.name ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    child: Text(
                      name.isEmpty ? '?' : name[0].toUpperCase(),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    name,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    user?.email ?? '',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  const Chip(
                    avatar: Icon(Icons.storefront_outlined, size: 18),
                    label: Text('Seller account'),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _Counter(value: productCount, label: 'Products'),
                      _Counter(value: orderCount, label: 'Orders'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                // StatefulBuilder: redraw just this tile after the change
                StatefulBuilder(
                  builder: (context, setLocalState) => ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Server'),
                    subtitle: Text(context.read<SellerRepository>().baseUrl),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await _changeServer(context);
                      if (context.mounted) setLocalState(() {});
                    },
                  ),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.sync),
                  title: Text('Auto-refresh'),
                  subtitle: Text('New orders are checked every 15 seconds'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('About'),
                  subtitle: const Text('eday Seller 1.0 · Flutter + BLoC'),
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'eday Seller',
                    applicationVersion: '1.0.0',
                    applicationIcon: const EdayLogo(
                      size: 26,
                      showSellerTag: false,
                    ),
                    children: const [
                      Text(
                        'Android app for sellers of the eday marketplace. '
                        'It shares one Node.js + PostgreSQL server with the '
                        'iOS buyer app, so orders and statuses sync in real time.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade700,
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: () => _logout(context),
            icon: const Icon(Icons.logout),
            label: const Text('Log out'),
          ),
        ],
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            '$value',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(label),
        ],
      ),
    );
  }
}
