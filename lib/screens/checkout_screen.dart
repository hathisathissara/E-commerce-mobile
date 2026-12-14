// lib/screens/checkout_screen.dart
import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import 'order_success_screen.dart';
import 'profile_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  static const String _draftKey = 'lumos_checkout_draft';

  final _step1Key = GlobalKey<FormState>();
  final _step2Key = GlobalKey<FormState>();

  int _currentStep = 0; // 0: Contact, 1: Delivery, 2: Payment & Review

  // Contact Information
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();

  // Delivery Address
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _postalCodeController = TextEditingController();
  final _notesController = TextEditingController();

  // Promo Code Accordion (Collapsed by default)
  final _couponController = TextEditingController();
  bool _promoExpanded = false;
  String? _appliedCoupon;
  double _discountAmount = 0;
  bool _couponLoading = false;
  String? _couponError;

  String _paymentMethod = 'COD'; // 'COD' or 'BankTransfer'
  File? _slipImage;

  Map<String, dynamic>? _settings;
  bool _submitting = false;
  bool _loadingProfile = false;

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isLoggedIn && auth.user != null) {
      _prefillMissingFromProfile(auth.user);
    }
    _loadSettings();
    _restoreDraftAndPrefill();

    for (final c in [
      _nameController,
      _phoneController,
      _emailController,
      _addressController,
      _cityController,
      _postalCodeController,
      _notesController,
    ]) {
      c.addListener(_saveDraft);
    }
  }

  Future<void> _restoreDraftAndPrefill() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftKey);
    if (raw != null) {
      try {
        final draft = jsonDecode(raw) as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            final s = (draft['step'] as num?)?.toInt() ?? 0;
            _currentStep = s.clamp(0, 2);
            _nameController.text = (draft['name'] ?? '').toString();
            _phoneController.text = (draft['phone'] ?? '').toString();
            _emailController.text = (draft['email'] ?? '').toString();
            _addressController.text = (draft['address'] ?? '').toString();
            _cityController.text = (draft['city'] ?? '').toString();
            _postalCodeController.text = (draft['postalCode'] ?? '').toString();
            _notesController.text = (draft['notes'] ?? '').toString();
            if (draft['paymentMethod'] == 'BankTransfer' ||
                draft['paymentMethod'] == 'COD') {
              _paymentMethod = draft['paymentMethod'];
            }
          });
        }
      } catch (_) {}
    }

    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isLoggedIn) {
      _prefillMissingFromProfile(auth.user);
      setState(() => _loadingProfile = true);
      await auth.refreshUser();
      if (!mounted) return;
      setState(() {
        _loadingProfile = false;
        _prefillMissingFromProfile(auth.user);
      });
    }
  }

  void _prefillMissingFromProfile(Map<String, dynamic>? user) {
    if (user == null) return;
    if (_nameController.text.isEmpty) {
      _nameController.text = (user['name'] ?? '').toString();
    }
    if (_phoneController.text.isEmpty) {
      _phoneController.text = (user['phone'] ?? '').toString();
    }
    if (_emailController.text.isEmpty) {
      _emailController.text = (user['email'] ?? '').toString();
    }
    if (_addressController.text.isEmpty) {
      _addressController.text = (user['address'] ?? '').toString();
    }
    if (_cityController.text.isEmpty) {
      _cityController.text = (user['city'] ?? '').toString();
    }
    if (_postalCodeController.text.isEmpty) {
      _postalCodeController.text = (user['postalCode'] ?? '').toString();
    }
  }

  void _useSavedAddress() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.user;
    if (user == null) return;
    setState(() {
      _nameController.text = (user['name'] ?? '').toString();
      _phoneController.text = (user['phone'] ?? '').toString();
      _emailController.text = (user['email'] ?? '').toString();
      _addressController.text = (user['address'] ?? '').toString();
      _cityController.text = (user['city'] ?? '').toString();
      _postalCodeController.text = (user['postalCode'] ?? '').toString();
    });
    _saveDraft();
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _draftKey,
      jsonEncode({
        'step': _currentStep,
        'name': _nameController.text,
        'phone': _phoneController.text,
        'email': _emailController.text,
        'address': _addressController.text,
        'city': _cityController.text,
        'postalCode': _postalCodeController.text,
        'notes': _notesController.text,
        'paymentMethod': _paymentMethod,
      }),
    );
  }

  Future<void> _clearDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
  }

  Future<void> _loadSettings() async {
    try {
      final data = await ApiService.fetchSettings();
      if (mounted) setState(() => _settings = data);
    } catch (e) {
      debugPrint('Failed to load settings: $e');
    }
  }

  Future<void> _pickSlipImage() async {
    final picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (pickedFile != null) {
      setState(() => _slipImage = File(pickedFile.path));
    }
  }

  Future<void> _applyCoupon(double cartTotal) async {
    final code = _couponController.text.trim();
    final email = _emailController.text.trim();

    if (code.isEmpty) return;
    if (email.isEmpty) {
      setState(() => _couponError = 'Please enter your email address first.');
      return;
    }

    setState(() {
      _couponLoading = true;
      _couponError = null;
    });

    try {
      final result = await ApiService.validateCoupon(
        code: code,
        totalAmount: cartTotal,
        email: email,
      );
      if (mounted) {
        setState(() {
          _appliedCoupon = result['code'];
          _discountAmount = (result['discountAmount'] as num).toDouble();
          _couponController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _couponError = e.toString().replaceAll('Exception: ', '');
          _appliedCoupon = null;
          _discountAmount = 0;
        });
      }
    } finally {
      if (mounted) setState(() => _couponLoading = false);
    }
  }

  void _nextStep() {
    if (_currentStep == 0) {
      if (_step1Key.currentState?.validate() ?? false) {
        setState(() => _currentStep = 1);
        _saveDraft();
      }
    } else if (_currentStep == 1) {
      if (_step2Key.currentState?.validate() ?? false) {
        setState(() => _currentStep = 2);
        _saveDraft();
      }
    }
  }

  Future<void> _placeOrder(
    CartProvider cart,
    double deliveryFee,
    double finalTotal,
  ) async {
    if (_paymentMethod == 'BankTransfer' && _slipImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please upload your bank transfer slip.'),
          backgroundColor: Colors.black,
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    setState(() => _submitting = true);

    try {
      String? slipUrl;
      if (_paymentMethod == 'BankTransfer' && _slipImage != null) {
        slipUrl = await ApiService.uploadBankSlip(_slipImage!);
      }

      final String orderId = await ApiService.placeOrder(
        customer: {
          'name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'phone': _phoneController.text.trim(),
          'address': _addressController.text.trim(),
          'city': _cityController.text.trim(),
          'postalCode': _postalCodeController.text.trim(),
          'deliveryNotes': _notesController.text.trim(),
        },
        items: cart.items.map((e) => e.toJson()).toList(),
        totalAmount: finalTotal,
        couponCode: _appliedCoupon,
        discountAmount: _discountAmount,
        shippingFee: deliveryFee,
        paymentMethod: _paymentMethod,
        bankSlip: slipUrl,
        token: auth.token,
      );

      await _clearDraft();
      cart.clearCart();

      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          glassRoute(OrderSuccessScreen(orderId: orderId)),
          (route) => route.isFirst,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.black,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _postalCodeController.dispose();
    _notesController.dispose();
    _couponController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cart = Provider.of<CartProvider>(context);
    final auth = Provider.of<AuthProvider>(context);

    final double regularSubtotal = cart.items.fold(
      0.0,
      (sum, item) => sum + (item.price * item.quantity),
    );
    final double productDiscount = cart.items.fold(
      0.0,
      (sum, item) =>
          sum +
          (item.discountPrice != null && item.discountPrice! < item.price
              ? (item.price - item.discountPrice!) * item.quantity
              : 0.0),
    );
    final double subtotal = cart.cartTotal;

    final double flatDelivery =
        (_settings?['deliveryCharge'] as num?)?.toDouble() ?? 350;
    final double threshold =
        (_settings?['freeDeliveryThreshold'] as num?)?.toDouble() ?? 5000;
    final double deliveryCharge = subtotal >= threshold ? 0 : flatDelivery;
    final double finalTotal =
        (subtotal + deliveryCharge - _discountAmount).clamp(0, double.infinity);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'CHECKOUT',
          style: TextStyle(
              fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          // 1. Monochrome Step Progress Indicator
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: GlassSurface(
              borderRadius: 18,
              opacity: 0.85,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Row(
                children: [
                  _buildStepPill(0, 'Contact'),
                  _buildStepDivider(_currentStep > 0),
                  _buildStepPill(1, 'Delivery'),
                  _buildStepDivider(_currentStep > 1),
                  _buildStepPill(2, 'Payment'),
                ],
              ),
            ),
          ),

          if (_loadingProfile)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: Colors.black,
                backgroundColor: Color(0xFFE5E5E7),
              ),
            ),

          // 2. Active Step Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _currentStep == 0
                    ? _buildStep1Contact(auth)
                    : _currentStep == 1
                        ? _buildStep2Delivery(auth)
                        : _buildStep3Payment(
                            cart,
                            regularSubtotal,
                            productDiscount,
                            subtotal,
                            deliveryCharge,
                            finalTotal,
                          ),
              ),
            ),
          ),
        ],
      ),
      // 3. Sticky Bottom Step Navigation / Place Order Bar
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: GlassSurface(
            borderRadius: 22,
            opacity: 0.9,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                if (_currentStep > 0) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.black,
                      side: BorderSide(color: Colors.black.withValues(alpha: 0.25)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 15),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _submitting
                        ? null
                        : () {
                            setState(() => _currentStep--);
                            _saveDraft();
                          },
                    child: const Text(
                      '← BACK',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _submitting || cart.items.isEmpty
                          ? null
                          : () {
                              if (_currentStep < 2) {
                                _nextStep();
                              } else {
                                _placeOrder(cart, deliveryCharge, finalTotal);
                              }
                            },
                      child: _submitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : Text(
                              _currentStep == 0
                                  ? 'CONTINUE →'
                                  : _currentStep == 1
                                      ? 'CONTINUE TO PAYMENT →'
                                      : 'PLACE ORDER • LKR ${finalTotal.toStringAsFixed(0)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 12.5,
                                letterSpacing: 0.8,
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepPill(int stepIndex, String label) {
    final bool active = _currentStep == stepIndex;
    final bool completed = _currentStep > stepIndex;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (stepIndex < _currentStep) {
            setState(() => _currentStep = stepIndex);
            _saveDraft();
          }
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: active || completed ? Colors.black : const Color(0xFFE5E5E7),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                completed ? '✓' : '${stepIndex + 1}',
                style: TextStyle(
                  color: active || completed ? Colors.white : Colors.grey[600],
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w900 : FontWeight.w600,
                  color: active || completed ? Colors.black : Colors.grey[500],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepDivider(bool active) {
    return Container(
      width: 14,
      height: 1.5,
      color: active ? Colors.black : Colors.black.withValues(alpha: 0.12),
    );
  }

  Widget _buildStep1Contact(AuthProvider auth) {
    return Form(
      key: _step1Key,
      child: _buildSectionCard(
        key: const ValueKey('step1'),
        title: '1. CONTACT INFORMATION',
        trailing: auth.isLoggedIn
            ? GestureDetector(
                onTap: () async {
                  await Navigator.push(
                    context,
                    glassRoute(const ProfileScreen()),
                  );
                  if (!mounted) return;
                  _useSavedAddress();
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '✓ Auto-filled • Edit',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              )
            : Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F3F5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Guest Checkout',
                  style: TextStyle(
                    color: Colors.grey[700],
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
        children: [
          _buildTextField(
            _nameController,
            'Full Name *',
            Icons.person_outline,
          ),
          const SizedBox(height: 12),
          _buildTextField(
            _phoneController,
            'Phone Number *',
            Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            validator: (val) {
              if (val == null || val.trim().length < 7) {
                return 'Enter a valid phone number';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          _buildTextField(
            _emailController,
            'Email Address *',
            Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty || !val.contains('@')) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStep2Delivery(AuthProvider auth) {
    return Form(
      key: _step2Key,
      child: _buildSectionCard(
        key: const ValueKey('step2'),
        title: '2. DELIVERY ADDRESS',
        trailing: auth.isLoggedIn
            ? GestureDetector(
                onTap: _useSavedAddress,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F3F5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Use saved address',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              )
            : null,
        children: [
          _buildTextField(
            _addressController,
            'Street Address *',
            Icons.location_on_outlined,
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _buildTextField(
                  _cityController,
                  'City *',
                  Icons.location_city_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _buildTextField(
                  _postalCodeController,
                  'Postal Code',
                  Icons.markunread_mailbox_outlined,
                  keyboardType: TextInputType.number,
                  requiredField: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildTextField(
            _notesController,
            'Additional Delivery Notes (Optional)',
            Icons.notes_outlined,
            maxLines: 2,
            requiredField: false,
          ),
        ],
      ),
    );
  }

  Widget _buildStep3Payment(
    CartProvider cart,
    double regularSubtotal,
    double productDiscount,
    double subtotal,
    double deliveryCharge,
    double finalTotal,
  ) {
    return Column(
      key: const ValueKey('step3'),
      children: [
        // Compact Review Card
        _buildSectionCard(
          title: 'DELIVERY SUMMARY',
          trailing: GestureDetector(
            onTap: () => setState(() => _currentStep = 1),
            child: const Text(
              'Edit',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          children: [
            Text(
              '${_nameController.text} • ${_phoneController.text}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 3),
            Text(
              '${_addressController.text}, ${_cityController.text}${_postalCodeController.text.isNotEmpty ? ' ${_postalCodeController.text}' : ''}',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            if (_notesController.text.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Note: ${_notesController.text.trim()}',
                style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.grey[500],
                    fontStyle: FontStyle.italic),
              ),
            ],
          ],
        ),

        const SizedBox(height: 14),

        // Promo Code Accordion (Collapsed by Default)
        GlassSurface(
          borderRadius: 20,
          opacity: 0.9,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _promoExpanded = !_promoExpanded),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.local_offer_outlined,
                            size: 18, color: Colors.black),
                        const SizedBox(width: 10),
                        const Text(
                          'Have a Promo Code?',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (_appliedCoupon != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _appliedCoupon!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    AnimatedRotation(
                      turns: _promoExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: Colors.black,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                child: _promoExpanded
                    ? Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: _appliedCoupon != null
                            ? Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F3F5),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '✓ $_appliedCoupon applied (-LKR ${_discountAmount.toStringAsFixed(0)})',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () => setState(() {
                                        _appliedCoupon = null;
                                        _discountAmount = 0;
                                      }),
                                      child: Text(
                                        'Remove',
                                        style: TextStyle(
                                          color: Colors.grey[700],
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _couponController,
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          decoration: InputDecoration(
                                            hintText: 'Enter promo code...',
                                            filled: true,
                                            fillColor: const Color(0xFFF5F5F7),
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 12),
                                            border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              borderSide: BorderSide.none,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.black,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 18, vertical: 14),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                        ),
                                        onPressed: _couponLoading
                                            ? null
                                            : () => _applyCoupon(subtotal),
                                        child: Text(
                                          _couponLoading ? '...' : 'APPLY',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_couponError != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        _couponError!,
                                        style: TextStyle(
                                          color: Colors.grey[800],
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Payment Method
        _buildSectionCard(
          title: '3. PAYMENT METHOD',
          children: [
            Row(
              children: [
                _buildPaymentOption(
                    'COD', 'Cash on Delivery', Icons.payments_outlined),
                const SizedBox(width: 10),
                _buildPaymentOption('BankTransfer', 'Bank Transfer',
                    Icons.account_balance_outlined),
              ],
            ),
            if (_paymentMethod == 'BankTransfer' && _settings != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F6F7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Bank Details:',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                    const SizedBox(height: 6),
                    Text('• Bank: ${_settings!['bankName'] ?? ''}',
                        style: const TextStyle(fontSize: 12)),
                    Text('• Name: ${_settings!['bankAccountName'] ?? ''}',
                        style: const TextStyle(fontSize: 12)),
                    Text('• Account: ${_settings!['bankAccountNumber'] ?? ''}',
                        style: const TextStyle(fontSize: 12)),
                    Text('• Branch: ${_settings!['bankBranch'] ?? ''}',
                        style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.black,
                          side: const BorderSide(color: Colors.black),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _pickSlipImage,
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: Text(
                          _slipImage == null
                              ? 'Upload Bank Slip *'
                              : 'Slip Selected ✓',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),

        const SizedBox(height: 14),

        // Order Summary
        _buildSectionCard(
          title: 'ORDER SUMMARY',
          children: [
            ...cart.items.map((item) {
              final unit = item.discountPrice ?? item.price;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${item.name} × ${item.quantity}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontSize: 12.5, color: Colors.grey[700]),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'LKR ${(unit * item.quantity).toStringAsFixed(0)}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              );
            }),
            const Divider(height: 18),
            _buildSummaryRow(
                'Subtotal', 'LKR ${regularSubtotal.toStringAsFixed(0)}'),
            if (productDiscount > 0)
              _buildSummaryRow('Offer Discount',
                  '- LKR ${productDiscount.toStringAsFixed(0)}'),
            _buildSummaryRow(
              'Delivery Fee',
              deliveryCharge == 0
                  ? 'FREE'
                  : 'LKR ${deliveryCharge.toStringAsFixed(0)}',
            ),
            if (_discountAmount > 0)
              _buildSummaryRow('Promo ($_appliedCoupon)',
                  '- LKR ${_discountAmount.toStringAsFixed(0)}'),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Grand Total',
                    style:
                        TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                Text(
                  'LKR ${finalTotal.toStringAsFixed(0)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 18),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionCard({
    Key? key,
    required String title,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Colors.grey[600],
                  letterSpacing: 1,
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    bool requiredField = true,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator ??
          (requiredField
              ? (val) =>
                  (val == null || val.trim().isEmpty) ? 'Required' : null
              : null),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 12.5, color: Colors.grey[600]),
        prefixIcon: Icon(icon, size: 19, color: Colors.black87),
        filled: true,
        fillColor: const Color(0xFFF7F7F8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Colors.black, width: 1.4),
        ),
      ),
    );
  }

  Widget _buildPaymentOption(String value, String label, IconData icon) {
    final isSelected = _paymentMethod == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _paymentMethod = value);
          _saveDraft();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            border: Border.all(
              color: isSelected
                  ? Colors.black
                  : Colors.black.withValues(alpha: 0.1),
              width: isSelected ? 1.8 : 1,
            ),
            borderRadius: BorderRadius.circular(14),
            color: isSelected ? const Color(0xFFF3F3F5) : Colors.white,
          ),
          child: Column(
            children: [
              Icon(icon, size: 22, color: Colors.black),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}
