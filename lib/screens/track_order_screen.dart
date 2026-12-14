// lib/screens/track_order_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import 'order_detail_screen.dart';
import 'support_screen.dart';

class TrackOrderScreen extends StatefulWidget {
  final String? initialOrderId;
  final bool showAppBar;

  const TrackOrderScreen({
    super.key,
    this.initialOrderId,
    this.showAppBar = false,
  });

  @override
  State<TrackOrderScreen> createState() => _TrackOrderScreenState();
}

class _TrackOrderScreenState extends State<TrackOrderScreen> {
  final _orderIdController = TextEditingController();
  final _phoneController = TextEditingController();
  Map<String, dynamic>? _order;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialOrderId != null &&
        widget.initialOrderId!.trim().isNotEmpty) {
      _orderIdController.text = widget.initialOrderId!.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) => _trackOrder(skipPhone: true));
    }
  }

  Future<void> _trackOrder({bool skipPhone = false}) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final id = _orderIdController.text.trim();
    final phone = _phoneController.text.trim();
    final bool isLoggedIn = auth.isLoggedIn;

    if (id.isEmpty) {
      setState(() => _error = 'Please enter your Order Number.');
      return;
    }

    if (!skipPhone && !isLoggedIn && phone.isEmpty) {
      setState(() => _error = 'Please enter the Phone Number used during checkout.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _order = null;
    });

    try {
      final result = await ApiService.trackOrder(
        id,
        phone: (skipPhone || isLoggedIn) ? null : phone,
        token: auth.token,
      );
      if (mounted) setState(() => _order = result);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _getStep(String status) {
    if (status == 'Pending' || status == 'Confirmed') return 1;
    if (status == 'Processing') return 2;
    if (status == 'Shipped' || status == 'Delivered') return 3;
    return 0;
  }

  @override
  void dispose() {
    _orderIdController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final bool isLoggedIn = auth.isLoggedIn;
    final String status = _order?['status'] ?? '';
    final int currentStep = _getStep(status);

    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Track or Cancel Order',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            isLoggedIn
                ? 'Enter your Order Number to view live status or cancel an eligible order.'
                : 'Enter your Order Number and Checkout Phone Number to verify and manage your order.',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.black.withValues(alpha: 0.07)),
            ),
            child: Column(
              children: [
                TextField(
                  controller: _orderIdController,
                  decoration: InputDecoration(
                    labelText: 'Order Number *',
                    hintText: 'Order ID or last 8 characters',
                    filled: true,
                    fillColor: const Color(0xFFF7F7F8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (!isLoggedIn) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Checkout Phone Number *',
                      hintText: 'e.g. 0771234567',
                      filled: true,
                      fillColor: const Color(0xFFF7F7F8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _loading ? null : () => _trackOrder(),
                    child: Text(
                      _loading
                          ? 'CHECKING...'
                          : (isLoggedIn
                              ? 'VIEW MY ORDER'
                              : 'VERIFY & VIEW ORDER'),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _error!,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ],

          if (_order != null) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                border:
                    Border.all(color: Colors.black.withValues(alpha: 0.07)),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, ${_order!['customer']?['name'] ?? 'Customer'}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Order #${_order!['_id'].toString().substring(_order!['_id'].toString().length - 8).toUpperCase()} • ${_order!['paymentMethod'] ?? 'COD'} (${_order!['paymentStatus'] ?? 'Pending'})',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
                  ),
                  const Divider(height: 26),

                  if (status == 'Cancelled')
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'This order has been Cancelled.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    )
                  else
                    Column(
                      children: [
                        _buildTimelineStep(1, 'Pending / Confirmed',
                            'Order received & verified', currentStep >= 1),
                        _buildTimelineStep(2, 'Processing',
                            'Order is being packed for dispatch',
                            currentStep >= 2),
                        _buildTimelineStep(3, 'Shipped / Delivered',
                            'Handed over to courier', currentStep >= 3,
                            isLast: true),
                      ],
                    ),

                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Amount',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15)),
                      Text(
                        'LKR ${(_order!['totalAmount'] as num? ?? 0).toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          glassRoute(
                            OrderDetailScreen(
                              order: _order!,
                              verifiedPhone: isLoggedIn
                                  ? null
                                  : _phoneController.text.trim(),
                            ),
                          ),
                        );
                        if (mounted &&
                            (isLoggedIn ||
                                _phoneController.text.trim().isNotEmpty)) {
                          _trackOrder();
                        }
                      },
                      child: Text(
                        _order!['canCancel'] == true
                            ? 'VIEW DETAILS / CANCEL ORDER →'
                            : 'VIEW ORDER DETAILS →',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                  ),
                  if (_order!['canCancel'] != true) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            glassRoute(const SupportScreen()),
                          );
                        },
                        child: const Text(
                          'Need help? Contact Support →',
                          style: TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );

    if (widget.showAppBar) {
      return Scaffold(
        backgroundColor: const Color(0xFFF7F7F8),
        appBar: AppBar(
          backgroundColor: Colors.white.withValues(alpha: 0.9),
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'TRACK / CANCEL ORDER',
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1),
          ),
          centerTitle: true,
        ),
        body: content,
      );
    }

    return content;
  }

  Widget _buildTimelineStep(
    int stepNum,
    String title,
    String subtitle,
    bool isActive, {
    bool isLast = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isActive ? Colors.black : Colors.grey[200],
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '$stepNum',
                style: TextStyle(
                  color: isActive ? Colors.white : Colors.grey[600],
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 28,
                color: isActive ? Colors.black : Colors.grey[200],
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: isActive ? Colors.black : Colors.grey,
                ),
              ),
              Text(subtitle,
                  style: TextStyle(fontSize: 11, color: Colors.grey[500])),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ],
    );
  }
}
