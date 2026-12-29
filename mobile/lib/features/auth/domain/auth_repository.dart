import 'package:roomsync/features/auth/domain/auth_user.dart';

abstract interface class AuthRepository {
  Future<bool> hasStoredToken();

  Future<AuthUser> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  });

  Future<AuthUser> login({required String email, required String password});

  Future<AuthUser> fetchCurrentUser();

  Future<AuthUser> updateProfile({required String name, required String email});

  Future<void> updatePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  });

  Future<void> logout();

  Future<void> clearLocalSession();
}
