import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/seller_repository.dart';
import 'data/server_config.dart';
import 'data/session_storage.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'state/auth_cubit.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final config = ServerConfig(prefs);
  final repository = SellerRepository(baseUrl: config.url);
  final authCubit = AuthCubit(
    repository: repository,
    storage: SessionStorage(prefs),
  );

  runApp(
    SellerApp(config: config, repository: repository, authCubit: authCubit),
  );
}

class SellerApp extends StatelessWidget {
  const SellerApp({
    super.key,
    required this.config,
    required this.repository,
    required this.authCubit,
  });

  final ServerConfig config;
  final SellerRepository repository;
  final AuthCubit authCubit;

  @override
  Widget build(BuildContext context) {
    // Repositories and the AuthCubit live above MaterialApp,
    // so every screen and every pushed route can read them.
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: config),
        RepositoryProvider.value(value: repository),
      ],
      child: BlocProvider.value(
        value: authCubit,
        child: MaterialApp(
          title: 'eday Seller',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          home: const AuthGate(),
        ),
      ),
    );
  }
}

/// Shows Login or the main app depending on AuthState.
/// All auth side effects (SnackBars, closing pushed screens) live here,
/// in ONE listener, so they never run twice.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  void _snack(BuildContext context, String text, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: error ? Colors.red.shade700 : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        switch (state) {
          case AuthFailure(:final message):
            _snack(context, message, error: true);
          case AuthLoggedIn(:final user):
            // close Register (or anything pushed over the login screen)
            Navigator.of(context).popUntil((route) => route.isFirst);
            _snack(context, 'Welcome, ${user.name}!');
          case AuthLoggedOut(:final message):
            Navigator.of(context).popUntil((route) => route.isFirst);
            if (message != null) _snack(context, message, error: true);
          case AuthSubmitting():
            break;
        }
      },
      // rebuild only when we switch between "logged in" and "not logged in"
      buildWhen: (previous, current) =>
          (previous is AuthLoggedIn) != (current is AuthLoggedIn),
      builder: (context, state) => switch (state) {
        AuthLoggedIn(:final user) => HomeShell(key: ValueKey(user.id)),
        _ => const LoginScreen(),
      },
    );
  }
}
