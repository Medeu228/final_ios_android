import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/seller_repository.dart';
import '../data/session_storage.dart';
import '../models/seller_user.dart';

sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => [];
}

/// Login screen. `message` explains why (e.g. "Session expired").
class AuthLoggedOut extends AuthState {
  const AuthLoggedOut({this.message});
  final String? message;

  @override
  List<Object?> get props => [message];
}

/// Login / register request in flight -> spinner on the button.
class AuthSubmitting extends AuthState {
  const AuthSubmitting();
}

/// Request failed -> red SnackBar, form stays on screen.
class AuthFailure extends AuthState {
  const AuthFailure(this.message);
  final String message;

  @override
  List<Object?> get props => [message];
}

class AuthLoggedIn extends AuthState {
  const AuthLoggedIn(this.user);
  final SellerUser user;

  @override
  List<Object?> get props => [user];
}

/// Who is logged in. Restores the saved session on app start.
class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required SellerRepository repository,
    required SessionStorage storage,
  }) : _repository = repository,
       _storage = storage,
       super(_restore(repository, storage)) {
    // e.g. "Аккаунт заблокирован администратором" or "Сессия истекла"
    _repository.onUnauthorized = (message) {
      if (state is AuthLoggedIn) logout(message: message);
    };
  }

  final SellerRepository _repository;
  final SessionStorage _storage;

  /// Saved session on the phone -> start logged in, no login screen.
  static AuthState _restore(
    SellerRepository repository,
    SessionStorage storage,
  ) {
    final saved = storage.load();
    if (saved == null) return const AuthLoggedOut();
    repository.token = saved.token;
    return AuthLoggedIn(saved.user);
  }

  SellerUser? get user {
    final current = state;
    return current is AuthLoggedIn ? current.user : null;
  }

  Future<void> login(String email, String password) =>
      _authenticate(() => _repository.login(email, password));

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _authenticate(
    () => _repository.registerSeller(
      name: name,
      email: email,
      password: password,
    ),
  );

  Future<void> _authenticate(Future<Session> Function() request) async {
    if (state is AuthSubmitting) return; // ignore double taps
    emit(const AuthSubmitting());
    try {
      final session = await request();
      if (isClosed) return;
      if (!session.user.isSeller) {
        emit(
          const AuthFailure(
            'This is a buyer account. Use the eday app on iPhone, '
            'or log in with a seller account.',
          ),
        );
        return;
      }
      _repository.token = session.token;
      await _storage.save(session);
      if (!isClosed) emit(AuthLoggedIn(session.user));
    } on ApiException catch (e) {
      if (!isClosed) emit(AuthFailure(e.message));
    }
  }

  Future<void> logout({String? message}) async {
    _repository.token = null;
    await _storage.clear();
    if (!isClosed) emit(AuthLoggedOut(message: message));
  }
}
