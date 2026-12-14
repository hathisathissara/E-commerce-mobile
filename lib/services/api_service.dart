// lib/services/api_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final bool isNetworkError;

  const ApiException(this.message, {this.isNetworkError = false});

  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl = "https://lumosstore.vercel.app/api";
  static const Duration requestTimeout = Duration(seconds: 15);

  static Future<http.Response> _send(Future<http.Response> request) async {
    try {
      return await request.timeout(requestTimeout);
    } on TimeoutException {
      throw const ApiException(
        'The server is taking too long to respond. Please check your connection and try again.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const ApiException(
        'No internet connection. Please connect to the internet and try again.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to reach the store. Please check your connection and try again.',
        isNetworkError: true,
      );
    }
  }

  static Future<http.StreamedResponse> _sendStream(
    Future<http.StreamedResponse> request,
  ) async {
    try {
      return await request.timeout(requestTimeout);
    } on TimeoutException {
      throw const ApiException(
        'The upload is taking too long. Please check your connection and try again.',
        isNetworkError: true,
      );
    } on SocketException {
      throw const ApiException(
        'No internet connection. Please connect to the internet and try again.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to reach the store. Please check your connection and try again.',
        isNetworkError: true,
      );
    }
  }

  static Future<http.Response> _get(Uri url, {Map<String, String>? headers}) {
    return _send(http.get(url, headers: headers));
  }

  static Future<http.Response> _post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
  }) {
    return _send(http.post(url, headers: headers, body: body));
  }

  static Future<http.Response> _put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
  }) {
    return _send(http.put(url, headers: headers, body: body));
  }

  static Future<http.Response> _delete(
    Uri url, {
    Map<String, String>? headers,
  }) {
    return _send(http.delete(url, headers: headers));
  }

  static dynamic _decode(http.Response response) {
    if (response.body.trim().isEmpty) {
      return <String, dynamic>{};
    }
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const ApiException(
        'The server returned an invalid response. Please try again.',
      );
    }
  }

  // Fetch all home screen data in one request
  static Future<Map<String, dynamic>> fetchHomeData() async {
    final response = await _get(Uri.parse('$baseUrl/mobile/home'));

    if (response.statusCode == 200) {
      final data = _decode(response);
      if (data is Map<String, dynamic>) return data;
      throw const ApiException('The store returned an unexpected response.');
    } else {
      throw const ApiException('Failed to load store data. Please try again.');
    }
  }

  // Fetch the public storefront catalog with populated product categories.
  static Future<Map<String, dynamic>> fetchShopCatalog() async {
    final response = await _get(Uri.parse('$baseUrl/mobile/catalog'));
    if (response.statusCode != 200) {
      throw const ApiException('Failed to load store products.');
    }

    final decoded = _decode(response);
    if (decoded is Map<String, dynamic> &&
        decoded['products'] is List &&
        decoded['categories'] is List) {
      return decoded;
    }
    throw const ApiException('The store returned an unexpected catalog response.');
  }

  static Future<List<dynamic>> fetchAllProducts() async {
    final catalog = await fetchShopCatalog();
    return catalog['products'] as List<dynamic>;
  }

  // Fetch store settings
  static Future<Map<String, dynamic>> fetchSettings() async {
    final response = await _get(Uri.parse('$baseUrl/settings'));

    if (response.statusCode == 200) {
      return _decode(response);
    } else {
      throw ApiException('Failed to load store settings');
    }
  }

  // Validate coupon code
  static Future<Map<String, dynamic>> validateCoupon({
    required String code,
    required double totalAmount,
    required String email,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/coupons/validate'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'code': code,
        'totalAmount': totalAmount,
        'email': email,
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Invalid coupon');
    }
  }

  // Upload bank slip image to Cloudinary
  static Future<String> uploadBankSlip(File imageFile) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/admin/upload'),
    );
    request.files.add(
      await http.MultipartFile.fromPath('file', imageFile.path),
    );

    final streamedResponse = await _sendStream(request.send());
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200) {
      final data = _decode(response);
      return data['url'];
    } else {
      throw ApiException('Bank slip upload failed');
    }
  }

  // Place final order (supports both Guest and Authenticated users)
  static Future<String> placeOrder({
    required Map<String, dynamic> customer,
    required List<Map<String, dynamic>> items,
    required double totalAmount,
    String? couponCode,
    double discountAmount = 0,
    double shippingFee = 0,
    required String paymentMethod,
    String? bankSlip,
    String? token,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final response = await _post(
      Uri.parse('$baseUrl/checkout'),
      headers: headers,
      body: jsonEncode({
        'customer': customer,
        'items': items,
        'totalAmount': totalAmount,
        'couponCode': couponCode,
        'discountAmount': discountAmount,
        'shippingFee': shippingFee,
        'paymentMethod': paymentMethod,
        'bankSlip': bankSlip,
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 201) {
      return data['orderId'];
    } else {
      throw ApiException(data['error'] ?? 'Failed to place order');
    }
  }

  // Track order by Order ID (with authenticated token OR Checkout Phone verification for guests)
  static Future<Map<String, dynamic>> trackOrder(
    String orderId, {
    String? phone,
    String? token,
  }) async {
    final bool hasPhone = phone != null && phone.trim().isNotEmpty;
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final response = await _post(
      Uri.parse('$baseUrl/orders/track'),
      headers: headers,
      body: jsonEncode({
        'orderId': orderId.trim(),
        if (hasPhone) 'phone': phone.trim(),
        'requirePhoneVerification': true,
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Order not found');
    }
  }

  // Verify an order number and load limited, ownership-checked order details.
  // Authenticated users are verified via their token; guests must also supply
  // the checkout phone number. Returns eligibility for cancellation.
  static Future<Map<String, dynamic>> verifyOrder({
    required String orderNumber,
    String? phone,
    String? token,
  }) async {
    final bool hasPhone = phone != null && phone.trim().isNotEmpty;
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final response = await _post(
      Uri.parse('$baseUrl/orders/verify'),
      headers: headers,
      body: jsonEncode({
        'orderNumber': orderNumber.trim(),
        if (hasPhone) 'phone': phone.trim(),
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ??
          'Order not found. Please check your order number and try again.');
    }
  }

  // Cancel an eligible order (or submit cancellation request for paid Bank Transfer)
  static Future<Map<String, dynamic>> cancelOrder({
    required String orderId,
    required String reason,
    String comments = '',
    String phone = '',
    String? token,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final response = await _post(
      Uri.parse('$baseUrl/orders/cancel'),
      headers: headers,
      body: jsonEncode({
        'orderId': orderId.trim(),
        'reason': reason,
        'comments': comments.trim(),
        'phone': phone.trim(),
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Failed to cancel order');
    }
  }

  // Prepare verified WhatsApp cancellation request using seller's DB WhatsApp number
  static Future<Map<String, dynamic>> createWhatsAppCancelRequest({
    required String orderId,
    required String reason,
    String message = '',
    String phone = '',
    String? token,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final response = await _post(
      Uri.parse('$baseUrl/orders/whatsapp-cancel-request'),
      headers: headers,
      body: jsonEncode({
        'orderId': orderId.trim(),
        'reason': reason,
        'message': message.trim(),
        'phone': phone.trim(),
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Failed to prepare WhatsApp request');
    }
  }

  // Search products and categories (matches website SearchOverlay)
  static Future<Map<String, dynamic>> searchProducts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return {'products': [], 'categories': []};
    }

    final response = await _get(
      Uri.parse(
        '$baseUrl/products/search?q=${Uri.encodeQueryComponent(trimmed)}',
      ),
    );

    if (response.statusCode == 200) {
      return _decode(response);
    } else {
      throw ApiException('Search failed');
    }
  }

  // Customer Email/Password Login
  static Future<Map<String, dynamic>> loginCustomer({
    required String email,
    required String password,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/mobile/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Login failed');
    }
  }

  // Request a password reset OTP for a registered email address.
  static Future<Map<String, dynamic>> requestPasswordResetOtp({
    required String email,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/auth/forgot-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email}),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } else {
      throw ApiException(
        data['error'] ?? 'Unable to send the verification code. Please try again.',
      );
    }
  }

  // Verify the 6-digit OTP and receive a short-lived reset token.
  static Future<Map<String, dynamic>> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/auth/verify-reset-otp'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'otp': otp}),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data is Map<String, dynamic> ? data : <String, dynamic>{};
    } else {
      throw ApiException(
        data['error'] ?? 'Invalid or expired verification code.',
      );
    }
  }

  // Complete the password reset using the short-lived reset token.
  static Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String password,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/auth/reset-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'resetToken': resetToken,
        'password': password,
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) return;

    throw ApiException(
      data['error'] ?? 'Unable to reset your password. Please try again.',
    );
  }

  // Customer Email/Password Registration
  static Future<Map<String, dynamic>> registerCustomer({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name, 'email': email, 'password': password}),
    );

    final data = _decode(response);
    if (response.statusCode == 201) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Registration failed');
    }
  }

  // Verify Google ID Token with Next.js backend
  static Future<Map<String, dynamic>> loginWithGoogle(String idToken) async {
    final response = await _post(
      Uri.parse('$baseUrl/mobile/auth/social'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'provider': 'google', 'idToken': idToken}),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Google Sign-In failed');
    }
  }

  // Fetch current logged-in user profile from database
  static Future<Map<String, dynamic>?> fetchProfile(String token) async {
    final response = await _get(
      Uri.parse('$baseUrl/auth/me'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final data = _decode(response);
      if (data is Map<String, dynamic> &&
          data['user'] is Map<String, dynamic>) {
        return data['user'] as Map<String, dynamic>;
      }
    }
    return null;
  }

  // Fetch logged-in user's order history
  static Future<List<dynamic>> fetchUserOrders(String token) async {
    final response = await _get(
      Uri.parse('$baseUrl/user/orders'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final decoded = _decode(response);
      if (decoded is List) return decoded;
      return [];
    } else {
      throw ApiException('Failed to load your orders');
    }
  }

  // Fetch logged-in user's wishlist from database
  static Future<List<Map<String, dynamic>>> fetchWishlist(String token) async {
    final response = await _get(
      Uri.parse('$baseUrl/user/wishlist'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final decoded = _decode(response);
      if (decoded is Map && decoded['wishlist'] is List) {
        return (decoded['wishlist'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      return [];
    } else {
      throw ApiException('Failed to load wishlist');
    }
  }

  // Toggle product in user's database wishlist
  static Future<List<Map<String, dynamic>>> toggleWishlistItem(
    String token,
    String productId,
  ) async {
    final response = await _post(
      Uri.parse('$baseUrl/user/wishlist'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'productId': productId}),
    );

    if (response.statusCode == 200) {
      final decoded = _decode(response);
      if (decoded is Map && decoded['wishlist'] is List) {
        return (decoded['wishlist'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      return [];
    } else {
      throw ApiException('Failed to update wishlist');
    }
  }

  // Update customer profile (Name, Phone, Address, City, Postal Code)
  static Future<Map<String, dynamic>> updateProfile({
    required String token,
    required String name,
    required String phone,
    required String address,
    String city = '',
    String postalCode = '',
  }) async {
    final response = await _put(
      Uri.parse('$baseUrl/auth/profile'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'name': name,
        'phone': phone,
        'address': address,
        'city': city,
        'postalCode': postalCode,
      }),
    );

    final data = _decode(response);
    if (response.statusCode == 200) {
      return data;
    } else {
      throw ApiException(data['error'] ?? 'Failed to update profile');
    }
  }

  // Fetch authenticated user's cart from database
  static Future<List<Map<String, dynamic>>> fetchCart(String token) async {
    final response = await _get(
      Uri.parse('$baseUrl/user/cart'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final decoded = _decode(response);
      if (decoded is Map && decoded['items'] is List) {
        return (decoded['items'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      return [];
    } else {
      throw ApiException('Failed to load cart');
    }
  }

  // Replace authenticated user's cart in database
  static Future<List<Map<String, dynamic>>> saveCart(
    String token,
    List<Map<String, dynamic>> items,
  ) async {
    final response = await _put(
      Uri.parse('$baseUrl/user/cart'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'items': items}),
    );

    if (response.statusCode == 200) {
      final decoded = _decode(response);
      if (decoded is Map && decoded['items'] is List) {
        return (decoded['items'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      return [];
    } else {
      throw ApiException('Failed to save cart');
    }
  }

  // Merge guest cart into authenticated user's backend cart
  static Future<List<Map<String, dynamic>>> mergeCart(
    String token,
    List<Map<String, dynamic>> items,
  ) async {
    final response = await _post(
      Uri.parse('$baseUrl/user/cart'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'items': items}),
    );

    if (response.statusCode == 200) {
      final decoded = _decode(response);
      if (decoded is Map && decoded['items'] is List) {
        return (decoded['items'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      return [];
    } else {
      throw ApiException('Failed to merge cart');
    }
  }

  // Clear authenticated user's backend cart
  static Future<void> clearRemoteCart(String token) async {
    await _delete(
      Uri.parse('$baseUrl/user/cart'),
      headers: {'Authorization': 'Bearer $token'},
    );
  }
}
