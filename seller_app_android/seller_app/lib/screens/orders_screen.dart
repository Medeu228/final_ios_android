import 'package:flutter/material.dart';
import '../api.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late Future<List<dynamic>> _future;

  static const _labels = {
    'new': 'Новый',
    'processing': 'В обработке',
    'shipped': 'В пути',
    'delivered': 'Доставлен',
    'cancelled': 'Отменён',
  };

  @override
  void initState() {
    super.initState();
    _future = Api.orders();
  }

  void _reload() => setState(() => _future = Api.orders());

  Future<void> _changeStatus(int id, String status) async {
    try {
      await Api.setOrderStatus(id, status);
      _reload();
    } on ApiException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
              child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${snap.error}', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _reload, child: const Text('Повторить')),
            ]),
          ));
        }
        final orders = snap.data!;
        if (orders.isEmpty) return const Center(child: Text('Заказов пока нет'));
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: orders.length,
            itemBuilder: (_, i) {
              final o = orders[i] as Map<String, dynamic>;
              final items = (o['items'] as List).cast<Map<String, dynamic>>();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Text('Заказ №${o['id']} — ${double.parse(o['total'].toString()).toStringAsFixed(0)} ₸',
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (s) => _changeStatus(o['id'], s),
                        itemBuilder: (_) =>
                            _labels.entries.map((e) => PopupMenuItem(value: e.key, child: Text(e.value))).toList(),
                        child: Chip(label: Text(_labels[o['status']] ?? o['status'])),
                      ),
                    ]),
                    Text('Покупатель: ${o['buyer_name']}'),
                    Text('Адрес: ${o['address']}'),
                    Text('Телефон: ${o['phone']}'),
                    const Divider(),
                    for (final it in items) Text('• ${it['title']} × ${it['quantity']}'),
                  ]),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
