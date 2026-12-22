import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../data/auth_repository.dart';
import '../data/user.dart';

// ---------- Events ----------

sealed class AuthEvent extends Equatable {
  const AuthEvent();
  @override
  List<Object?> get props => [];
}

final class AuthStarted extends AuthEvent {
  const AuthStarted();
}

final class LoginRequested extends AuthEvent {
  const LoginRequested(this.email, this.password);
  final String email;
  final String password;
  @override
  List<Object?> get props => [email];
}

final class SignupRequested extends AuthEvent {
  const SignupRequested(this.name, this.email, this.password);
  final String name;
  final String email;
  final String password;
  @override
  List<Object?> get props => [name, email];
}

final class LogoutRequested extends AuthEvent {
  const LogoutRequested();
}

/// The API reported that the session can no longer be refreshed.
final class SessionExpired extends AuthEvent {
  const SessionExpired();
}

// ---------- States ----------

sealed class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

final class AuthInitial extends AuthState {
  const AuthInitial();
}

final class AuthLoading extends AuthState {
  const AuthLoading();
}

final class Authenticated extends AuthState {
  const Authenticated(this.user);
  final User user;
  @override
  List<Object?> get props => [user];
}

final class Unauthenticated extends AuthState {
  const Unauthenticated({this.error});
  final String? error;
  @override
  List<Object?> get props => [error];
}

// ---------- Bloc ----------

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._repo) : super(const AuthInitial()) {
    on<AuthStarted>(_onStarted);
    on<LoginRequested>((e, emit) => _authenticate(emit, () => _repo.login(email: e.email, password: e.password)));
    on<SignupRequested>(
      (e, emit) => _authenticate(emit, () => _repo.signup(name: e.name, email: e.email, password: e.password)),
    );
    on<LogoutRequested>(_onLogout);
    on<SessionExpired>(_onLogout);
  }

  final AuthRepository _repo;

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    try {
      final user = await _repo.currentUser();
      emit(user == null ? const Unauthenticated() : Authenticated(user));
    } on ApiException catch (e) {
      emit(Unauthenticated(error: e.isNetwork ? e.message : null));
    }
  }

  Future<void> _authenticate(Emitter<AuthState> emit, Future<User> Function() action) async {
    emit(const AuthLoading());
    try {
      emit(Authenticated(await action()));
    } catch (e) {
      emit(Unauthenticated(error: describeError(e)));
    }
  }

  Future<void> _onLogout(AuthEvent event, Emitter<AuthState> emit) async {
    if (state is Unauthenticated) return;
    await _repo.logout();
    emit(const Unauthenticated());
  }
}
