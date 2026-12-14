// lib/providers/auth_provider.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';

class AuthProvider with ChangeNotifier {
  // Paste your Web Application Google Client ID from Google Cloud Console
  static const String _webClientId =
      "418156032226-koogibe8trhnj8t00bisfokst7u7gfa3.apps.googleusercontent.com";

  static final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  static final Future<void> _googleSignInInitialization = _googleSignIn
      .initialize(serverClientId: _webClientId);

  String? _token;
  Map<String, dynamic>? _user;
  bool _isLoading = false;
  bool _initialized = false;
  String? _initializationError;
  Future<void>? _initializeFuture;

  String? get token => _token;
  Map<String, dynamic>? get user => _user;
  bool get isLoggedIn => _token != null && _user != null;
  bool get isLoading => _isLoading;
  bool get isInitialized => _initialized;
  String? get initializationError => _initializationError;

  AuthProvider();

  // Restore the saved session once. Network refresh happens in the background
  // so startup can never hang indefinitely on an API request.
  Future<void> initialize({bool force = false}) {
    if (force) {
      _initializeFuture = null;
      _initialized = false;
      _initializationError = null;
      notifyListeners();
    }
    return _initializeFuture ??= _initializeSession();
  }

  Future<void> _initializeSession() async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 8),
      );
      final savedToken = prefs.getString('lumos_token');
      final savedUser = prefs.getString('lumos_user');

      if (savedToken != null && savedToken.isNotEmpty && savedUser != null) {
        try {
          final decoded = jsonDecode(savedUser);
          if (decoded is Map<String, dynamic>) {
            _token = savedToken;
            _user = decoded;
          } else {
            await _clearStoredSession(prefs);
          }
        } catch (_) {
          await _clearStoredSession(prefs);
        }
      }
      _initializationError = null;
    } catch (_) {
      _token = null;
      _user = null;
      _initializationError = 'We could not restore your saved session. Please retry or continue as a guest.';
    } finally {
      _initialized = true;
      notifyListeners();
    }

    if (_token != null) {
      unawaited(refreshUser());
    }
  }

  Future<void> _clearStoredSession(SharedPreferences prefs) async {
    await prefs.remove('lumos_token');
    await prefs.remove('lumos_user');
    _token = null;
    _user = null;
  }

  Future<void> continueAsGuest() async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 8),
      );
      await _clearStoredSession(prefs);
    } catch (_) {
      _token = null;
      _user = null;
    }
    _initializationError = null;
    _initialized = true;
    notifyListeners();
  }

  // Refresh user profile from backend database
  Future<void> refreshUser() async {
    if (_token == null) return;
    try {
      final freshUser = await ApiService.fetchProfile(_token!);
      if (freshUser != null) {
        await _saveSession(_token!, freshUser);
      }
    } catch (_) {
      // Keep cached session if offline
    }
  }

  Future<void> _saveSession(String token, Map<String, dynamic> user) async {
    _token = token;
    _user = user;
    _initialized = true;
    _initializationError = null;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 8),
      );
      await prefs.setString('lumos_token', token);
      await prefs.setString('lumos_user', jsonEncode(user));
    } catch (_) {
      // The in-memory session still works if local persistence fails.
    }
  }

  // Email & Password Login
  Future<void> login(String email, String password) async {
    _isLoading = true;
    notifyListeners();
    try {
      final data = await ApiService.loginCustomer(
        email: email,
        password: password,
      );
      await _saveSession(data['token'], data['user']);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Email & Password Registration
  Future<void> register(String name, String email, String password) async {
    _isLoading = true;
    notifyListeners();
    try {
      final data = await ApiService.registerCustomer(
        name: name,
        email: email,
        password: password,
      );
      await _saveSession(data['token'], data['user']);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Password recovery (no session is created until the user signs in again).
  Future<Map<String, dynamic>> requestPasswordReset(String email) {
    return ApiService.requestPasswordResetOtp(email: email);
  }

  Future<Map<String, dynamic>> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) {
    return ApiService.verifyPasswordResetOtp(email: email, otp: otp);
  }

  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String password,
  }) {
    return ApiService.resetPassword(
      email: email,
      resetToken: resetToken,
      password: password,
    );
  }

  // Native Google Sign-In
  Future<bool> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _googleSignInInitialization;
      final GoogleSignInAccount googleUser = await _googleSignIn.authenticate();

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      final String? idToken = googleAuth.idToken;

      if (idToken == null) {
        throw const ApiException(
          'Google Sign-In could not be completed. Please try again.',
        );
      }

      final data = await ApiService.loginWithGoogle(idToken);
      await _saveSession(data['token'], data['user']);
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Update user profile details in state and local storage
  Future<void> updateProfile({
    required String name,
    required String phone,
    required String address,
    String city = '',
    String postalCode = '',
  }) async {
    if (_token == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      final res = await ApiService.updateProfile(
        token: _token!,
        name: name,
        phone: phone,
        address: address,
        city: city,
        postalCode: postalCode,
      );
      final updatedUser = res['user'];
      await _saveSession(_token!, updatedUser);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Logout
  Future<void> logout() async {
    _token = null;
    _user = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 8),
      );
      await _clearStoredSession(prefs);
    } catch (_) {
      // The user is already signed out in memory.
    }
    try {
      await _googleSignInInitialization;
      await _googleSignIn.signOut();
    } catch (_) {}
  }
}
