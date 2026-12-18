import 'package:flutter/material.dart';
import 'api.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.loadToken();
  runApp(const EdaySellerApp());
}

class EdaySellerApp extends StatelessWidget {
  const EdaySellerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'eday Seller',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: Api.isLoggedIn ? const HomeScreen() : const LoginScreen(),
    );
  }
}
