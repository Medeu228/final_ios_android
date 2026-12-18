import 'package:flutter/material.dart';
import '../api.dart';

String money(dynamic v) => '${double.parse(v.toString()).toStringAsFixed(0)} ₸';

class ListingsScreen extends StatefulWidget {
  const ListingsScreen({super.key});

  @override
  State<ListingsScreen> createState() => _ListingsScreenState();
}

class _ListingsScreenState extends State<ListingsScreen> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = Api.products();
  }

  void _reload() => setState(() => _future = Api.products());

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  /// Диалог добавления (p == null) или редактирования товара.
  Future<void> _edit([Map<String, dynamic>? p]) async {
    final title = TextEditingController(text: p?['title'] ?? '');
    final desc = TextEditingController(text: p?['description'] ?? '');
    final price = TextEditingController(
        text: p == null ? '' : double.parse(p['price'].toString()).toStringAsFixed(0));
    final stock = TextEditingController(text: p == null ? '1' : p['stock'].toString());
    final category = TextEditingController(text: p?['category'] ?? 'Разное');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(p == null ? 'Новый товар' : 'Редактировать товар'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Название')),
            TextField(controller: desc, decoration: const InputDecoration(labelText: 'Описание')),
            TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Цена, ₸')),
            TextField(
                controller: stock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Остаток, шт')),
            TextField(controller: category, decoration: const InputDecoration(labelText: 'Категория')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.saveProduct(
        id: p?['id'],
        title: title.text,
        description: desc.text,
        price: price.text,
        stock: stock.text,
        category: category.text,
        imageUrl: p?['image_url'] ?? '',
      );
      _reload();
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить товар?'),
        content: Text(p['title']),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Нет')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      final hidden = await Api.deleteProduct(p['id']);
      if (hidden) _snack('Товар есть в заказах, поэтому скрыт из каталога (остаток 0)');
      _reload();
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add)),
      body: FutureBuilder<List<dynamic>>(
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
          final items = snap.data!;
          if (items.isEmpty) return const Center(child: Text('Товаров пока нет'));
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final p = items[i] as Map<String, dynamic>;
                final out = (p['stock'] as int) == 0;
                return ListTile(
                  onTap: () => _edit(p),
                  title: Text(p['title']),
                  subtitle: Text('${p['category']} · остаток: ${p['stock']}${out ? ' (скрыт)' : ''}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(money(p['price'])),
                    IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delete(p)),
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
