// lib/screens/support_screen.dart
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import 'track_order_screen.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const List<String> _reasons = [
    'Ordered by mistake',
    'Ordered the wrong product',
    'Found a better price',
    'Delivery takes too long',
    'Changed my mind',
    'Other',
  ];

  String _sellerWhatsApp = '';
  String _contactEmail = '';
  bool _loadingSettings = true;

  List<dynamic> _userOrders = [];
  final _orderNumberController = TextEditingController();
  final _phoneController = TextEditingController();
  final _messageController = TextEditingController();
  String _selectedReason = _reasons[0];
  bool _showOrders = false;

  bool _verifying = false;
  Map<String, dynamic>? _verified;
  Map<String, dynamic>? _eligibility;
  String? _verifyError;

  bool _submitting = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    try {
      final settings = await ApiService.fetchSettings();
      final rawWa = (settings['whatsappNumber'] ?? '').toString();
      final cleanedWa = rawWa.replaceAll(RegExp(r'[^\d]'), '');
      if (mounted) {
        setState(() {
          _sellerWhatsApp = cleanedWa;
          _contactEmail = (settings['contactEmail'] ?? '').toString();
          _loadingSettings = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSettings = false);
    }

    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isLoggedIn && auth.token != null) {
      if ((auth.user?['phone'] ?? '').toString().isNotEmpty) {
        _phoneController.text = (auth.user?['phone'] ?? '').toString();
      }
      try {
        final orders = await ApiService.fetchUserOrders(auth.token!);
        if (mounted) setState(() => _userOrders = orders);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _orderNumberController.dispose();
    _phoneController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String _shortId(String id) =>
      id.length > 8 ? id.substring(id.length - 8).toUpperCase() : id;

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.black,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _copyOrderNumber(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) _showSnack('Order number copied successfully');
    } catch (_) {
      if (mounted) {
        _showSnack(
          'Could not copy the order number. Please select it manually.',
        );
      }
    }
  }

  Future<void> _pasteOrderNumber() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = (data?.text ?? '').trim();
      if (text.isEmpty) {
        setState(
          () => _verifyError =
              'Your clipboard is empty. Copy an order number first.',
        );
        return;
      }
      setState(() {
        _orderNumberController.text = text
            .replaceFirst(RegExp(r'^#'), '')
            .trim();
        _verified = null;
        _eligibility = null;
        _verifyError = null;
        _notice = null;
      });
    } catch (_) {
      setState(
        () => _verifyError = 'Could not access the clipboard. Please paste your order number manually.',
      );
    }
  }

  void _resetVerification() {
    _verified = null;
    _eligibility = null;
    _verifyError = null;
    _notice = null;
  }

  Future<void> _verifyOrder({String? overrideOrderNumber}) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final target = (overrideOrderNumber ?? _orderNumberController.text).trim();
    final phone = _phoneController.text.trim();

    setState(() {
      _verifyError = null;
      _notice = null;
    });

    if (target.isEmpty) {
      setState(() => _verifyError = 'Please enter your order number.');
      return;
    }
    if (!auth.isLoggedIn && phone.isEmpty) {
      setState(
        () => _verifyError =
            'Please enter the phone number used during checkout.',
      );
      return;
    }

    setState(() {
      _verifying = true;
      _verified = null;
      _eligibility = null;
    });

    try {
      final data = await ApiService.verifyOrder(
        orderNumber: target,
        phone: auth.isLoggedIn ? '' : phone,
        token: auth.token,
      );
      if (!mounted) return;
      setState(() {
        _verified = data;
        _eligibility = (data['eligibility'] is Map)
            ? Map<String, dynamic>.from(data['eligibility'])
            : null;
        final order = data['order'];
        if (order is Map) {
          _orderNumberController.text = (order['orderNumber'] ?? target)
              .toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifyError = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _openWhatsAppUrl(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _showSnack('Could not open WhatsApp on this device.');
    }
  }

  Future<void> _openDirectWhatsApp() async {
    if (_sellerWhatsApp.length < 8) {
      _showSnack('Seller WhatsApp number is not configured.');
      return;
    }
    final text = Uri.encodeComponent(
      'Hello, I need assistance with my order at The Lumos Store.',
    );
    await _openWhatsAppUrl('https://wa.me/$_sellerWhatsApp?text=$text');
  }

  Future<void> _contactSupport() async {
    if (_contactEmail.isNotEmpty) {
      final uri = Uri(
        scheme: 'mailto',
        path: _contactEmail,
        query: 'subject=Order cancellation assistance',
      );
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    }
    await _openDirectWhatsApp();
  }

  Future<void> _submitWhatsAppCancelRequest() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final order = _verified?['order'];
    if (order is! Map) {
      setState(
        () => _verifyError =
            'Please verify your order before requesting cancellation.',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _notice = null;
    });
    try {
      final res = await ApiService.createWhatsAppCancelRequest(
        orderId: (order['_id'] ?? '').toString(),
        reason: _selectedReason,
        message: _messageController.text.trim(),
        phone: auth.isLoggedIn ? '' : _phoneController.text.trim(),
        token: auth.token,
      );

      if (!mounted) return;
      setState(() {
        _notice =
            (res['notice'] ??
                    'Opening WhatsApp does not cancel the order. Please send the message and wait for the seller to review it.')
                .toString();
      });
      _showSnack(
        'WhatsApp request prepared. Order stays active until seller approves cancellation.',
      );

      final String waUrl = (res['whatsappUrl'] ?? '').toString();
      if (waUrl.isNotEmpty) {
        await _openWhatsAppUrl(waUrl);
      }
    } catch (e) {
      if (mounted) {
        _showSnack(e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'SUPPORT & HELP',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Quick Support Actions
            Row(
              children: [
                Expanded(
                  child: GlassTapScale(
                    onTap: _loadingSettings ? null : _openDirectWhatsApp,
                    child: _quickActionCard(
                      icon: Icons.chat_bubble_outline,
                      iconBg: const Color(0xFF25D366).withValues(alpha: 0.14),
                      iconColor: const Color(0xFF128C7E),
                      title: 'WhatsApp Support',
                      subtitle: 'Chat with seller',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassTapScale(
                    onTap: () {
                      Navigator.push(
                        context,
                        glassRoute(const TrackOrderScreen(showAppBar: true)),
                      );
                    },
                    child: _quickActionCard(
                      icon: Icons.local_shipping_outlined,
                      iconBg: const Color(0xFFF3F3F5),
                      iconColor: Colors.black,
                      title: 'Track My Order',
                      subtitle: 'Lookup & cancel',
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            if (_contactEmail.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.black.withValues(alpha: 0.06),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.email_outlined, size: 19),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'General Inquiry: $_contactEmail',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 18),

            _buildCancellationAssistant(auth),
          ],
        ),
      ),
    );
  }

  Widget _quickActionCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  Widget _buildCancellationAssistant(AuthProvider auth) {
    final order = (_verified?['order'] is Map)
        ? Map<String, dynamic>.from(_verified!['order'])
        : null;
    final canCancel = _eligibility?['canCancel'] == true;
    final isGuest = !auth.isLoggedIn;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.black.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'ORDER CANCELLATION ASSISTANCE',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Enter your order number, paste it from your order details, or pick an order from your history. We verify it securely before showing any details.',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey[600],
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),

          // Order number input with paste + verify
          Text(
            'Enter Your Order Number',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _orderNumberController,
            autocorrect: false,
            onChanged: (_) {
              if (_verified != null || _verifyError != null) {
                setState(_resetVerification);
              }
            },
            decoration: InputDecoration(
              hintText: 'Paste or enter your order number',
              prefixIcon: const Icon(Icons.receipt_long_outlined, size: 18),
              suffixIcon: TextButton(
                onPressed: _pasteOrderNumber,
                child: const Text(
                  'Paste',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
              filled: true,
              fillColor: const Color(0xFFF7F7F8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tip: open your order details and tap the copy icon to copy the order number.',
            style: TextStyle(fontSize: 10.5, color: Colors.grey[500]),
          ),

          // Guest phone number
          if (isGuest) ...[
            const SizedBox(height: 14),
            Text(
              'Checkout Phone Number',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              onChanged: (_) {
                if (_verified != null || _verifyError != null) {
                  setState(_resetVerification);
                }
              },
              decoration: InputDecoration(
                hintText: 'e.g. 0771234567',
                prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                filled: true,
                fillColor: const Color(0xFFF7F7F8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Guests must provide the same phone number used at checkout. No account is required.',
              style: TextStyle(fontSize: 10.5, color: Colors.grey[500]),
            ),
          ],

          // Authenticated: choose from history
          if (!isGuest) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F7F8),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Signed in as ${auth.user?['name'] ?? 'Customer'}. Ownership is verified automatically.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => setState(() => _showOrders = !_showOrders),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _showOrders
                                ? 'Hide my orders'
                                : 'Select from My Orders',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _showOrders
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_showOrders) ...[
                    const SizedBox(height: 10),
                    if (_userOrders.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'You do not have any orders on this account yet.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[500],
                          ),
                        ),
                      )
                    else
                      ..._userOrders.map((o) {
                        final id = (o['_id'] ?? '').toString();
                        final status = (o['status'] ?? '').toString();
                        final total = (o['totalAmount'] as num? ?? 0);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() {
                                _showOrders = false;
                                _orderNumberController.text = id;
                              });
                              _verifyOrder(overrideOrderNumber: id);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.black.withValues(alpha: 0.06),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '#${_shortId(id)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                  Text(
                                    status,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  Text(
                                    'LKR ${total.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ],
              ),
            ),
          ],

          if (_verifyError != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.black.withValues(alpha: 0.1)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _verifyError!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          GlassTapScale(
            onTap: _verifying ? null : () => _verifyOrder(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: _verifying
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'VERIFY ORDER',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 0.8,
                      ),
                    ),
            ),
          ),

          if (order != null) ...[
            const SizedBox(height: 18),
            _buildVerifiedPreview(order, canCancel),
          ],
        ],
      ),
    );
  }

  Widget _buildVerifiedPreview(Map<String, dynamic> order, bool canCancel) {
    final orderNumber = (order['orderNumber'] ?? '').toString();
    final status = (order['status'] ?? 'Pending').toString();
    final paymentMethod = (order['paymentMethod'] ?? 'COD').toString();
    final paymentStatus = (order['paymentStatus'] ?? 'Pending').toString();
    final total = (order['totalAmount'] as num? ?? 0);
    final createdAtRaw = (order['createdAt'] ?? '').toString();
    final items = (order['items'] is List) ? order['items'] as List : [];
    final eligibilityMessage = (_eligibility?['message'] ?? '').toString();
    final cancellation = (order['cancellation'] is Map)
        ? order['cancellation']
        : {};

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VERIFIED ORDER NUMBER',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: Colors.grey[500],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          SelectableText(
                            orderNumber,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: () => _copyOrderNumber(orderNumber),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.black.withValues(alpha: 0.08),
                                ),
                              ),
                              child: const Icon(Icons.copy_rounded, size: 14),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Placed ${_formatDate(createdAtRaw)}',
                        style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${paymentMethod == 'BankTransfer' ? 'Bank Transfer' : 'COD'} • $paymentStatus',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PRODUCTS',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Colors.grey[500],
                  ),
                ),
                const SizedBox(height: 8),
                ...items.map((raw) {
                  final item = (raw is Map) ? raw : {};
                  final name = (item['name'] ?? 'Item').toString();
                  final qty = (item['quantity'] as num? ?? 1).toInt();
                  final num orig = (item['price'] as num? ?? 0);
                  final num? disc = item['discountPrice'] as num?;
                  final num unit = (disc != null && disc > 0 && disc < orig)
                      ? disc
                      : orig;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$name × $qty',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          'LKR ${(unit * qty).toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Order total',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'LKR ${total.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (canCancel) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Text(
                      eligibilityMessage,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey[700],
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedReason,
                    decoration: InputDecoration(
                      labelText: 'Cancellation Reason *',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: _reasons
                        .map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(
                              r,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedReason = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _messageController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Additional Message (Optional)',
                      hintText: 'Any extra details for the seller...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Text(
                      'Important: This opens WhatsApp with a pre-filled message. Your order is NOT cancelled until you send the message and the seller reviews and processes the cancellation. Stock, payment status and refunds stay unchanged until then.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey[600],
                        height: 1.45,
                      ),
                    ),
                  ),
                  if (_notice != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _notice!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  GlassTapScale(
                    onTap: _submitting ? null : _submitWhatsAppCancelRequest,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: _submitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'REQUEST CANCELLATION VIA WHATSAPP',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 11.5,
                                letterSpacing: 0.7,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cancellation unavailable',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: Colors.grey[900],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    eligibilityMessage,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey[700],
                      height: 1.4,
                    ),
                  ),
                  if ((cancellation['status'] ?? 'none').toString() !=
                      'none') ...[
                    const SizedBox(height: 4),
                    Text(
                      'Current cancellation state: ${(cancellation['status'] ?? '').toString().toUpperCase()}'
                      '${(cancellation['reason'] ?? '').toString().isNotEmpty ? ' • ${cancellation['reason']}' : ''}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  GlassTapScale(
                    onTap: _contactSupport,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'CONTACT SUPPORT',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 11.5,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }
}
