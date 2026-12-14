// lib/providers/cart_provider.dart
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';

class CartItem {
  final String id;
  final String name;
  final double price;
  final double? discountPrice;
  final String image;
  int quantity;

  CartItem({
    required this.id,
    required this.name,
    required this.price,
    this.discountPrice,
    required this.image,
    this.quantity = 1,
  });

  Map<String, dynamic> toJson() => {
        '_id': id,
        'name': name,
        'price': price,
        'discountPrice': discountPrice,
        'image': image,
        'quantity': quantity,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
        id: (json['_id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        price: (json['price'] as num?)?.toDouble() ?? 0,
        discountPrice: json['discountPrice'] != null
            ? (json['discountPrice'] as num).toDouble()
            : null,
        image: (json['image'] ?? '').toString(),
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      );
}

class CartProvider with ChangeNotifier {
  static const String _guestCartKey = 'lumos_cart';

  List<CartItem> _items = [];
  String? _authToken;
  bool _isSyncing = false;

  List<CartItem> get items => _items;
  bool get isSyncing => _isSyncing;

  int get cartCount => _items.fold(0, (sum, item) => sum + item.quantity);

  double get cartTotal => _items.fold(
        0.0,
        (sum, item) => sum + ((item.discountPrice ?? item.price) * item.quantity),
      );

  CartProvider() {
    loadGuestCart();
  }

  /// Load guest cart from device storage
  Future<void> loadGuestCart() async {
    if (_authToken != null) return;
    final prefs = await SharedPreferences.getInstance();
    final String? cartString = prefs.getString(_guestCartKey);
    if (cartString != null) {
      try {
        final List<dynamic> decoded = jsonDecode(cartString);
        _items = decoded
            .whereType<Map<String, dynamic>>()
            .map((item) => CartItem.fromJson(item))
            .where((item) => item.id.isNotEmpty && item.quantity > 0)
            .toList();
        notifyListeners();
      } catch (_) {
        await prefs.remove(_guestCartKey);
      }
    }
  }

  Future<void> _saveGuestCart() async {
    final prefs = await SharedPreferences.getInstance();
    if (_items.isEmpty) {
      await prefs.remove(_guestCartKey);
    } else {
      final String encoded = jsonEncode(_items.map((e) => e.toJson()).toList());
      await prefs.setString(_guestCartKey, encoded);
    }
  }

  /// Synchronize cart whenever auth state changes (Guest <-> Logged-in)
  Future<void> syncWithAuth(String? token) async {
    if (_authToken == token) return;
    final String? previousToken = _authToken;
    _authToken = token;

    if (token != null && token.isNotEmpty) {
      _isSyncing = true;
      notifyListeners();

      try {
        final prefs = await SharedPreferences.getInstance();
        final String? rawGuest = prefs.getString(_guestCartKey);
        List<Map<String, dynamic>> guestItems = [];

        if (rawGuest != null) {
          try {
            final decoded = jsonDecode(rawGuest);
            if (decoded is List) {
              guestItems = decoded.whereType<Map<String, dynamic>>().toList();
            }
          } catch (_) {}
        }

        // Fallback to in-memory guest items if prefs hadn't flushed
        if (guestItems.isEmpty && previousToken == null && _items.isNotEmpty) {
          guestItems = _items.map((e) => e.toJson()).toList();
        }

        final List<Map<String, dynamic>> synced = guestItems.isNotEmpty
            ? await ApiService.mergeCart(token, guestItems)
            : await ApiService.fetchCart(token);

        _items = synced.map((e) => CartItem.fromJson(e)).toList();
        await prefs.remove(_guestCartKey);
      } catch (_) {
        // Keep current items if offline; next sync will retry
      } finally {
        _isSyncing = false;
        notifyListeners();
      }
    } else if (previousToken != null) {
      // User logged out: clear authenticated cart state
      _items = [];
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_guestCartKey);
      notifyListeners();
    }
  }

  Future<void> refreshCart() async {
    if (_authToken == null) {
      await loadGuestCart();
      return;
    }
    _isSyncing = true;
    notifyListeners();
    try {
      final synced = await ApiService.fetchCart(_authToken!);
      _items = synced.map((e) => CartItem.fromJson(e)).toList();
    } catch (_) {
      // ignore transient network errors
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _persistState() async {
    if (_authToken != null) {
      try {
        final synced = await ApiService.saveCart(
          _authToken!,
          _items.map((e) => e.toJson()).toList(),
        );
        _items = synced.map((e) => CartItem.fromJson(e)).toList();
        notifyListeners();
      } catch (_) {
        // Keep optimistic state on transient error
      }
    } else {
      await _saveGuestCart();
    }
  }

  void addToCart(CartItem newItem, {int quantity = 1}) {
    final safeQty = quantity < 1 ? 1 : quantity;
    final index = _items.indexWhere((item) => item.id == newItem.id);
    if (index >= 0) {
      _items[index].quantity += safeQty;
    } else {
      newItem.quantity = safeQty;
      _items.add(newItem);
    }
    notifyListeners();
    _persistState();
  }

  void updateQuantity(String id, int newQty) {
    if (newQty <= 0) {
      removeFromCart(id);
      return;
    }
    final index = _items.indexWhere((item) => item.id == id);
    if (index >= 0) {
      _items[index].quantity = newQty;
      notifyListeners();
      _persistState();
    }
  }

  void removeFromCart(String id) {
    _items.removeWhere((item) => item.id == id);
    notifyListeners();
    _persistState();
  }

  void clearCart() {
    _items.clear();
    notifyListeners();
    if (_authToken != null) {
      ApiService.clearRemoteCart(_authToken!).catchError((_) {});
    } else {
      _saveGuestCart();
    }
  }
}
