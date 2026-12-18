import 'package:flutter/material.dart';
import '../api.dart';
import 'listings_screen.dart';
import 'login_screen.dart';
import 'orders_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  Future<void> _logout() async {
    await Api.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Мои товары', 'Заказы'];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_index]),
        actions: [IconButton(onPressed: _logout, icon: const Icon(Icons.logout), tooltip: 'Выйти')],
      ),
      // Ключ по индексу заставляет экран перезагрузить данные при переключении вкладки
      body: _index == 0 ? const ListingsScreen(key: ValueKey('l')) : const OrdersScreen(key: ValueKey('o')),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Товары'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Заказы'),
        ],
      ),
    );
  }
}
