import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class ThemeModeStorage {
  Future<String?> readThemeMode();
  Future<void> writeThemeMode(String value);
}

class SecureThemeModeStorage implements ThemeModeStorage {
  SecureThemeModeStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _themeModeKey = 'roomsync_theme_mode';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readThemeMode() async {
    try {
      return await _storage.read(key: _themeModeKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeThemeMode(String value) async {
    try {
      await _storage.write(key: _themeModeKey, value: value);
    } catch (_) {
      // Best-effort persistence; theme change still applies in memory.
    }
  }
}

final themeModeStorageProvider = Provider<ThemeModeStorage>((ref) {
  return SecureThemeModeStorage();
});

class ThemeModeController extends Notifier<ThemeMode> {
  bool _hasUserOverride = false;

  ThemeModeStorage get _storage => ref.read(themeModeStorageProvider);

  @override
  ThemeMode build() {
    _hasUserOverride = false;
    unawaited(_restoreThemeMode());
    return ThemeMode.system;
  }

  Future<void> _restoreThemeMode() async {
    final stored = await _storage.readThemeMode();
    if (_hasUserOverride || stored == null) {
      return;
    }
    state = _decode(stored);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _hasUserOverride = true;
    state = mode;
    await _storage.writeThemeMode(_encode(mode));
  }

  static String _encode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  static ThemeMode _decode(String value) {
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }
}

final themeModeControllerProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
