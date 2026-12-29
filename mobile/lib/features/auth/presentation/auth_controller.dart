import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:roomsync/core/errors/api_exception.dart';
import 'package:roomsync/core/network/dio_provider.dart';
import 'package:roomsync/features/auth/data/auth_repository_impl.dart';
import 'package:roomsync/features/auth/domain/auth_repository.dart';
import 'package:roomsync/features/auth/domain/auth_user.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.isSubmitting = false,
    this.errorMessage,
  });

  const AuthState.unknown() : this(status: AuthStatus.unknown);

  const AuthState.unauthenticated({String? errorMessage})
    : this(status: AuthStatus.unauthenticated, errorMessage: errorMessage);

  const AuthState.authenticated(AuthUser user)
    : this(status: AuthStatus.authenticated, user: user);

  final AuthStatus status;
  final AuthUser? user;
  final bool isSubmitting;
  final String? errorMessage;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
    bool clearUser = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends Notifier<AuthState> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    final unauthorizedSignal = ref.watch(unauthorizedSignalProvider);
    void onUnauthorized() {
      state = const AuthState.unauthenticated(
        errorMessage: 'Your session expired. Please sign in again.',
      );
    }

    unauthorizedSignal.addListener(onUnauthorized);
    ref.onDispose(() => unauthorizedSignal.removeListener(onUnauthorized));

    unawaited(_restoreSession());
    return const AuthState.unknown();
  }

  Future<void> _restoreSession() async {
    try {
      final hasToken = await _repository.hasStoredToken();
      if (!hasToken) {
        state = const AuthState.unauthenticated();
        return;
      }

      final user = await _repository.fetchCurrentUser();
      state = AuthState.authenticated(user);
    } on ApiException {
      await _repository.clearLocalSession();
      state = const AuthState.unauthenticated();
    } catch (_) {
      state = const AuthState.unauthenticated();
    }
  }

  Future<bool> login({required String email, required String password}) async {
    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final user = await _repository.login(email: email, password: password);
      state = AuthState.authenticated(user);
      return true;
    } on ApiException catch (error) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage: error.firstFieldError('email') ?? error.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage: 'Unable to sign in right now. Please try again.',
      );
      return false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final user = await _repository.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
      );
      state = AuthState.authenticated(user);
      return true;
    } on ApiException catch (error) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage:
            error.firstFieldError('email') ??
            error.firstFieldError('password') ??
            error.firstFieldError('name') ??
            error.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.unauthenticated,
        isSubmitting: false,
        errorMessage:
            'Unable to create your account right now. Please try again.',
      );
      return false;
    }
  }

  Future<AuthUser> updateProfile({
    required String name,
    required String email,
  }) async {
    final updated = await _repository.updateProfile(name: name, email: email);
    state = AuthState.authenticated(updated);
    return updated;
  }

  Future<void> updatePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) {
    return _repository.updatePassword(
      currentPassword: currentPassword,
      password: password,
      passwordConfirmation: passwordConfirmation,
    );
  }

  Future<void> logout() async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    await _repository.logout();
    state = const AuthState.unauthenticated();
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
