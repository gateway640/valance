import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLockConfig {
  const AppLockConfig({
    required this.enabled,
    required this.hasPin,
    required this.biometricEnabled,
  });

  final bool enabled;
  final bool hasPin;
  final bool biometricEnabled;
}

class AppLockService {
  AppLockService({
    FlutterSecureStorage? secureStorage,
    LocalAuthentication? localAuth,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _localAuth = localAuth ?? LocalAuthentication();

  final FlutterSecureStorage _secureStorage;
  final LocalAuthentication _localAuth;

  static const _kEnabledKey = 'omr_app_lock_enabled';
  static const _kBiometricKey = 'omr_app_lock_biometric';
  static const _kPinSaltKey = 'omr_app_lock_pin_salt';
  static const _kPinHashKey = 'omr_app_lock_pin_hash';

  Future<AppLockConfig> getConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_kEnabledKey) ?? false;
    final bio = prefs.getBool(_kBiometricKey) ?? false;
    final hash = await _readSecure(_kPinHashKey);
    return AppLockConfig(
      enabled: enabled && hash != null && hash.isNotEmpty,
      hasPin: hash != null && hash.isNotEmpty,
      biometricEnabled: bio,
    );
  }

  Future<bool> canUseBiometrics() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'Unlock Valance OMR',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> enableWithPin({
    required String pin,
    required bool biometricEnabled,
  }) async {
    if (pin.trim().length < 4) {
      throw ArgumentError('PIN must be at least 4 digits');
    }
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final hashB64 = await _hashPin(pin.trim(), saltBytes);

    await _writeSecure(_kPinSaltKey, base64Encode(saltBytes));
    await _writeSecure(_kPinHashKey, hashB64);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, true);
    await prefs.setBool(_kBiometricKey, biometricEnabled);
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBiometricKey, enabled);
  }

  Future<void> disableLock() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, false);
    await prefs.setBool(_kBiometricKey, false);
    await _deleteSecure(_kPinSaltKey);
    await _deleteSecure(_kPinHashKey);
  }

  Future<bool> verifyPin(String pin) async {
    final saltB64 = await _readSecure(_kPinSaltKey);
    final hashB64 = await _readSecure(_kPinHashKey);
    if (saltB64 == null || hashB64 == null) return false;
    final saltBytes = base64Decode(saltB64);
    final candidateHash = await _hashPin(pin.trim(), saltBytes);
    return candidateHash == hashB64;
  }

  Future<String> _hashPin(String pin, List<int> salt) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 20000,
      bits: 256,
    );
    final key = await pbkdf2.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
    final bytes = await key.extractBytes();
    return base64Encode(bytes);
  }

  Future<String?> _readSecure(String key) async {
    try {
      return await _secureStorage.read(key: key);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('fallback_$key');
    }
  }

  Future<void> _writeSecure(String key, String value) async {
    try {
      await _secureStorage.write(key: key, value: value);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fallback_$key', value);
    }
  }

  Future<void> _deleteSecure(String key) async {
    try {
      await _secureStorage.delete(key: key);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('fallback_$key');
    }
  }
}
