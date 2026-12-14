// lib/screens/order_detail_screen.dart
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import 'support_screen.dart';
import 'track_order_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  final Map<String, dynamic> order;
  final String? verifiedPhone;
  final bool openCancelOnStart;

  const OrderDetailScreen({
    super.key,
    required this.order,
    this.verifiedPhone,
    this.openCancelOnStart = false,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  static const List<String> _reasons = [
    'Ordered by mistake',
    'Found a better price',
    'Delivery takes too long',
    'Ordered the wrong product',
    'Changed my mind',
    'Other',
  ];

  late Map<String, dynamic> _order;

  @override
  void initState() {
    super.initState();
    _order = Map<String, dynamic>.from(widget.order);
    if (widget.openCancelOnStart && _isEligibleForCancel) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openCancelBottomSheet();
      });
    }
  }

  bool get _isEligibleForCancel {
    final status = (_order['status'] ?? '').toString();
    final cancelStatus =
        (_order['cancellation'] is Map
                ? _order['cancellation']['status']
                : 'none')
            .toString();
    final eligibleStatus =
        status == 'Pending' || status == 'Confirmed' || status == 'Processing';
    final alreadyCancelledOrRequested =
        cancelStatus == 'requested' ||
        cancelStatus == 'approved' ||
        cancelStatus == 'cancelled';
    return eligibleStatus && !alreadyCancelledOrRequested;
  }

  void _copyOrderNumber(String value) {
    Clipboard.setData(ClipboardData(text: value))
        .then((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Order number copied successfully'),
              backgroundColor: Colors.black,
              duration: Duration(seconds: 2),
            ),
          );
        })
        .catchError((Object error) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not copy the order number. Please select it manually.',
              ),
              backgroundColor: Colors.black,
              duration: Duration(seconds: 2),
            ),
          );
        });
  }

  void _openCancelBottomSheet() {
    String selectedReason = _reasons[0];
    final commentsController = TextEditingController();
    String? errorText;
    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isPaidBank =
                _order['paymentMethod'] == 'BankTransfer' &&
                _order['paymentStatus'] == 'Completed';

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cancel Order',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (isPaidBank)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F7),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Paid Bank Transfer orders submit a Cancellation Request for admin approval & manual refund.',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    const Text(
                      'Select Reason *',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    RadioGroup<String>(
                      groupValue: selectedReason,
                      onChanged: (val) {
                        if (val != null) {
                          setSheetState(() => selectedReason = val);
                        }
                      },
                      child: Column(
                        children: _reasons
                            .map(
                              (r) => RadioListTile<String>(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: Colors.black,
                                title: Text(
                                  r,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                value: r,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: commentsController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: selectedReason == 'Other'
                            ? 'Explanation *'
                            : 'Additional Comments (Optional)',
                        filled: true,
                        fillColor: const Color(0xFFF7F7F8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.black,
                              side: const BorderSide(color: Colors.black),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => Navigator.pop(sheetCtx),
                            child: const Text(
                              'KEEP ORDER',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.black,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: submitting
                                ? null
                                : () async {
                                    if (selectedReason == 'Other' &&
                                        commentsController.text
                                            .trim()
                                            .isEmpty) {
                                      setSheetState(
                                        () => errorText = 'Please explain your cancellation reason.',
                                      );
                                      return;
                                    }

                                    final auth = Provider.of<AuthProvider>(
                                      context,
                                      listen: false,
                                    );

                                    final confirmed = await showDialog<bool>(
                                      context: ctx,
                                      builder: (dlgCtx) => AlertDialog(
                                        backgroundColor: Colors.white,
                                        title: const Text(
                                          'Are you sure you want to cancel this order?',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 16,
                                          ),
                                        ),
                                        content: Text(
                                          'Reason: $selectedReason',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Colors.grey[700],
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(dlgCtx, false),
                                            child: const Text(
                                              'Keep Order',
                                              style: TextStyle(
                                                color: Colors.black,
                                              ),
                                            ),
                                          ),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.black,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () =>
                                                Navigator.pop(dlgCtx, true),
                                            child: const Text(
                                              'Yes, Cancel Order',
                                            ),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirmed != true) return;
                                    if (!ctx.mounted) return;
                                    setSheetState(() {
                                      submitting = true;
                                      errorText = null;
                                    });

                                    try {
                                      final res = await ApiService.cancelOrder(
                                        orderId: _order['_id'].toString(),
                                        reason: selectedReason,
                                        comments: commentsController.text,
                                        phone: auth.isLoggedIn
                                            ? ''
                                            : (widget.verifiedPhone ?? ''),
                                        token: auth.token,
                                      );

                                      if (sheetCtx.mounted) {
                                        Navigator.pop(sheetCtx);
                                      }
                                      if (mounted && res['order'] is Map) {
                                        setState(() {
                                          _order = Map<String, dynamic>.from(
                                            res['order'],
                                          );
                                        });
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  (res['message'] ??
                                                          'Order updated')
                                                      .toString(),
                                                ),
                                                backgroundColor: Colors.black,
                                              ),
                                            );
                                      }
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setSheetState(() {
                                          submitting = false;
                                          errorText = e.toString().replaceAll(
                                            'Exception: ',
                                            '',
                                          );
                                        });
                                      }
                                    }
                                  },
                            child: Text(
                              submitting ? '...' : 'CONTINUE',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final String orderId = (_order['_id'] ?? '').toString();
    final String shortId = orderId.length > 8
        ? orderId.substring(orderId.length - 8).toUpperCase()
        : orderId;
    final String status = (_order['status'] ?? 'Pending').toString();
    final String paymentMethod = (_order['paymentMethod'] ?? 'COD').toString();
    final String paymentStatus = (_order['paymentStatus'] ?? 'Pending')
        .toString();
    final Map customer = (_order['customer'] is Map) ? _order['customer'] : {};
    final List items = (_order['items'] is List) ? _order['items'] : [];
    final num total = (_order['totalAmount'] as num?) ?? 0;
    final Map cancellation = (_order['cancellation'] is Map)
        ? _order['cancellation']
        : {};
    final String cancelStatus = (cancellation['status'] ?? 'none').toString();
    final String createdAtRaw = (_order['createdAt'] ?? '').toString();
    final String formattedDate = _formatDate(createdAtRaw);

    double regularSubtotal = 0;
    double offerDiscount = 0;
    for (final rawItem in items) {
      if (rawItem is! Map) continue;
      final num orig = (rawItem['price'] as num?) ?? 0;
      final num? disc = rawItem['discountPrice'] as num?;
      final int qty = (rawItem['quantity'] as num?)?.toInt() ?? 1;
      final num unit = (disc != null && disc > 0 && disc < orig) ? disc : orig;
      regularSubtotal += orig * qty;
      if (unit < orig) {
        offerDiscount += (orig - unit) * qty;
      }
    }
    final num shippingFee = (_order['shippingFee'] as num?) ?? 0;
    final num promoDiscount = (_order['discountAmount'] as num?) ?? 0;
    final String couponCode = (_order['couponCode'] ?? '').toString();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        surfaceTintColor: Colors.transparent,
        title: Text(
          'ORDER #$shortId',
          style: const TextStyle(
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
            // Status Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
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
                        'ORDER STATUS',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey[500],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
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
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'ORDER NUMBER',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey[500],
                        ),
                      ),
                      const SizedBox(width: 8),
                      SelectableText(
                        '#$shortId',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _copyOrderNumber('#$shortId'),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F3F5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.black.withValues(alpha: 0.06),
                            ),
                          ),
                          child: const Icon(Icons.copy_rounded, size: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (formattedDate.isNotEmpty) ...[
                    Text(
                      'Placed on $formattedDate',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    'Payment: ${paymentMethod == 'COD' ? 'Cash on Delivery' : 'Bank Transfer'} ($paymentStatus)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildProgressTimeline(status),
                  if (cancelStatus != 'none') ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F5F7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Cancellation Status: ${cancelStatus.toUpperCase()}${cancellation['reason'] != null && cancellation['reason'].toString().isNotEmpty ? ' • ${cancellation['reason']}' : ''}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Delivery Info
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DELIVERY INFORMATION',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey[500],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${customer['name'] ?? ''} • ${customer['phone'] ?? ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${customer['address'] ?? ''}${(customer['city'] ?? '').toString().isNotEmpty ? ', ${customer['city']}' : ''}${(customer['postalCode'] ?? '').toString().isNotEmpty ? ' ${customer['postalCode']}' : ''}',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey[700]),
                  ),
                  if ((_order['deliveryNotes'] ?? '')
                      .toString()
                      .isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Note: ${_order['deliveryNotes']}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Items
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ORDERED ITEMS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey[500],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...items.map((item) {
                    final img = (item['image'] ?? '').toString();
                    final num orig = (item['price'] as num?) ?? 0;
                    final num? disc = item['discountPrice'] as num?;
                    final num unit = (disc != null && disc > 0 && disc < orig)
                        ? disc
                        : orig;
                    final int qty = (item['quantity'] as num?)?.toInt() ?? 1;
                    final String size = (item['size'] ?? '').toString();
                    final String color = (item['color'] ?? '').toString();
                    final String variant = [
                      if (size.isNotEmpty) 'Size: $size',
                      if (color.isNotEmpty) 'Color: $color',
                    ].join(' • ');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: img.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: img,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 48,
                                    height: 48,
                                    color: const Color(0xFFF3F3F5),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (item['name'] ?? '').toString(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                if (variant.isNotEmpty)
                                  Text(
                                    variant,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey[600],
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                Text(
                                  'Qty: $qty × LKR ${unit.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey[500],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'LKR ${(unit * qty).toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 22),
                  _priceRow(
                    'Subtotal',
                    'LKR ${regularSubtotal.toStringAsFixed(0)}',
                  ),
                  if (offerDiscount > 0)
                    _priceRow(
                      'Product Discount',
                      '-LKR ${offerDiscount.toStringAsFixed(0)}',
                    ),
                  if (promoDiscount > 0)
                    _priceRow(
                      couponCode.isNotEmpty
                          ? 'Promo ($couponCode)'
                          : 'Promo Discount',
                      '-LKR ${promoDiscount.toStringAsFixed(0)}',
                    ),
                  _priceRow(
                    'Delivery Fee',
                    shippingFee > 0
                        ? 'LKR ${shippingFee.toStringAsFixed(0)}'
                        : 'Free',
                  ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Grand Total',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        'LKR ${total.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            if (status == 'Shipped') ...[
              GlassTapScale(
                onTap: () {
                  Navigator.push(
                    context,
                    glassRoute(
                      TrackOrderScreen(
                        initialOrderId: orderId,
                        showAppBar: true,
                      ),
                    ),
                  );
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'TRACK ORDER →',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            if (_isEligibleForCancel)
              GlassTapScale(
                onTap: _openCancelBottomSheet,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'CANCEL ORDER',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    side: const BorderSide(color: Colors.black),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    Navigator.push(context, glassRoute(const SupportScreen()));
                  },
                  child: const Text(
                    'NEED HELP? CONTACT SUPPORT →',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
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

  Widget _priceRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressTimeline(String status) {
    if (status == 'Cancelled') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F3F5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel_outlined, size: 16, color: Colors.black),
            const SizedBox(width: 8),
            Text(
              'This order has been cancelled.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey[800],
              ),
            ),
          ],
        ),
      );
    }

    const steps = [
      'Pending',
      'Confirmed',
      'Processing',
      'Shipped',
      'Delivered',
    ];
    const labels = ['Pending', 'Confirmed', 'Packing', 'Shipped', 'Delivered'];
    final currentIndex = steps.indexOf(status);

    return Column(
      children: [
        Row(
          children: List.generate(steps.length * 2 - 1, (i) {
            if (i.isOdd) {
              final stepIdx = (i - 1) ~/ 2;
              final completed = currentIndex > stepIdx;
              return Expanded(
                child: Container(
                  height: 2,
                  color: completed
                      ? Colors.black
                      : Colors.black.withValues(alpha: 0.12),
                ),
              );
            }
            final stepIdx = i ~/ 2;
            final reached = currentIndex >= stepIdx;
            final isCurrent = currentIndex == stepIdx;
            return Container(
              width: isCurrent ? 12 : 9,
              height: isCurrent ? 12 : 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: reached ? Colors.black : Colors.white,
                border: Border.all(
                  color: reached
                      ? Colors.black
                      : Colors.black.withValues(alpha: 0.25),
                  width: 1.5,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(labels.length, (i) {
            final reached = currentIndex >= i;
            return Text(
              labels[i],
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: reached ? FontWeight.w800 : FontWeight.w500,
                color: reached ? Colors.black : Colors.grey[500],
              ),
            );
          }),
        ),
      ],
    );
  }
}
