// lib/screens/my_orders_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import 'login_screen.dart';
import 'order_detail_screen.dart';
import 'track_order_screen.dart';

class MyOrdersScreen extends StatefulWidget {
  final bool showAppBar;
  final VoidCallback? onContinueShopping;

  const MyOrdersScreen({
    super.key,
    this.showAppBar = true,
    this.onContinueShopping,
  });

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<dynamic> _orders = [];
  bool _loading = true;
  String? _error;
  String _statusFilter = 'All';
  String _searchQuery = '';
  bool _showSearch = false;
  int _visibleCount = 10;

  final _searchController = TextEditingController();

  static const List<String> _filters = [
    'All',
    'Pending',
    'Confirmed',
    'Processing',
    'Shipped',
    'Delivered',
    'Cancelled',
  ];

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    final token = Provider.of<AuthProvider>(context, listen: false).token;
    if (token == null) {
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final orders = await ApiService.fetchUserOrders(token);
      if (mounted) {
        setState(() {
          _orders = orders;
          _visibleCount = 10;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  int _countForStatus(String status) {
    if (status == 'All') return _orders.length;
    return _orders.where((o) => o is Map && o['status'] == status).length;
  }

  List<dynamic> get _filteredOrders {
    final q = _searchQuery.trim().toLowerCase();
    return _orders.where((o) {
      if (o is! Map) return false;
      final matchesStatus =
          _statusFilter == 'All' || o['status'] == _statusFilter;
      if (!matchesStatus) return false;

      if (q.isEmpty) return true;
      final id = (o['_id'] ?? '').toString().toLowerCase();
      final shortId = id.length > 8 ? id.substring(id.length - 8) : id;
      if (id.contains(q) || shortId.contains(q)) return true;

      final items = (o['items'] is List) ? o['items'] as List : [];
      return items.any((item) =>
          item is Map &&
          (item['name'] ?? '').toString().toLowerCase().contains(q));
    }).toList();
  }

  bool _isEligibleToCancel(Map<String, dynamic> order) {
    final status = (order['status'] ?? '').toString();
    final cancelStatus =
        (order['cancellation'] is Map ? order['cancellation']['status'] : 'none')
            .toString();
    final eligibleStatus =
        status == 'Pending' || status == 'Confirmed' || status == 'Processing';
    final locked = cancelStatus == 'requested' ||
        cancelStatus == 'approved' ||
        cancelStatus == 'cancelled';
    return eligibleStatus && !locked;
  }

  Future<void> _openOrderDetails(
    Map<String, dynamic> order, {
    bool openCancelImmediately = false,
  }) async {
    await Navigator.push(
      context,
      glassRoute(
        OrderDetailScreen(
          order: order,
          openCancelOnStart: openCancelImmediately,
        ),
      ),
    );
    if (mounted) _loadOrders();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final filtered = _filteredOrders;
    final displayed = filtered.take(_visibleCount).toList();
    final hasMore = filtered.length > displayed.length;

    final Widget bodyContent = !auth.isLoggedIn
        ? _buildGuestView()
        : _loading
            ? _buildLoadingSkeleton()
            : _error != null
                ? _buildErrorView()
                : Column(
                    children: [
                      // Search & Filter Bar
                      if (_orders.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  child: TextField(
                                    controller: _searchController,
                                    onChanged: (val) => setState(() {
                                      _searchQuery = val;
                                      _visibleCount = 10;
                                    }),
                                    decoration: InputDecoration(
                                      hintText:
                                          'Search by Order # or product...',
                                      hintStyle: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey[500]),
                                      prefixIcon: const Icon(Icons.search,
                                          size: 18, color: Colors.black87),
                                      suffixIcon: _searchQuery.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(Icons.close,
                                                  size: 16),
                                              onPressed: () {
                                                _searchController.clear();
                                                setState(
                                                    () => _searchQuery = '');
                                              },
                                            )
                                          : null,
                                      filled: true,
                                      fillColor: Colors.white,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              vertical: 0),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: BorderSide(
                                            color: Colors.black
                                                .withValues(alpha: 0.08)),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: BorderSide(
                                            color: Colors.black
                                                .withValues(alpha: 0.08)),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          height: 50,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            itemCount: _filters.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final status = _filters[index];
                              final count = _countForStatus(status);
                              final selected = _statusFilter == status;
                              return GestureDetector(
                                onTap: () => setState(() {
                                  _statusFilter = status;
                                  _visibleCount = 10;
                                }),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  decoration: BoxDecoration(
                                    color:
                                        selected ? Colors.black : Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: selected
                                          ? Colors.black
                                          : Colors.black
                                              .withValues(alpha: 0.09),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        status,
                                        style: TextStyle(
                                          color: selected
                                              ? Colors.white
                                              : Colors.black87,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (count > 0) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? Colors.white
                                                    .withValues(alpha: 0.2)
                                                : const Color(0xFFF1F1F3),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '$count',
                                            style: TextStyle(
                                              color: selected
                                                  ? Colors.white
                                                  : Colors.black87,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                      Expanded(
                        child: displayed.isEmpty
                            ? _buildEmptyState()
                            : RefreshIndicator(
                                color: Colors.black,
                                onRefresh: _loadOrders,
                                child: ListView.builder(
                                  padding: EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    widget.showAppBar ? 24 : 104,
                                  ),
                                  itemCount:
                                      displayed.length + (hasMore ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (index == displayed.length) {
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(top: 6),
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.black,
                                            side: const BorderSide(
                                                color: Colors.black),
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 13),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14)),
                                          ),
                                          onPressed: () => setState(
                                              () => _visibleCount += 10),
                                          child: Text(
                                            'LOAD MORE ORDERS (${filtered.length - displayed.length} remaining)',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    final order = displayed[index]
                                        as Map<String, dynamic>;
                                    return _buildOrderCard(order);
                                  },
                                ),
                              ),
                      ),
                    ],
                  );

    if (!widget.showAppBar) {
      return bodyContent;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        surfaceTintColor: Colors.transparent,
        title: _showSearch
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: const InputDecoration(
                  hintText: 'Search Order # or product...',
                  border: InputBorder.none,
                ),
              )
            : const Text(
                'MY ORDERS',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1),
              ),
        centerTitle: !_showSearch,
        actions: [
          IconButton(
            icon: Icon(_showSearch ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _searchController.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
        ],
      ),
      body: bodyContent,
    );
  }

  Widget _buildGuestView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const GlassSurface(
              borderRadius: 32,
              padding: EdgeInsets.all(22),
              child: Icon(Icons.receipt_long_outlined,
                  size: 48, color: Colors.black87),
            ),
            const SizedBox(height: 18),
            const Text(
              'Sign In to View Your Orders',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Sign in to manage your orders, or verify a guest order using your Order Number and Phone Number.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[500]),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () async {
                  await Navigator.push(
                    context,
                    glassRoute(const LoginScreen()),
                  );
                  if (mounted) _loadOrders();
                },
                child: const Text('SIGN IN',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.black,
                  side: const BorderSide(color: Colors.black),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.local_shipping_outlined, size: 18),
                label: const Text('GUEST ORDER LOOKUP',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                onPressed: () {
                  Navigator.push(
                    context,
                    glassRoute(const TrackOrderScreen(showAppBar: true)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: 3,
      itemBuilder: (_, _) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassSkeleton(width: 110, height: 16, borderRadius: 8),
                GlassSkeleton(width: 75, height: 22, borderRadius: 20),
              ],
            ),
            SizedBox(height: 14),
            GlassSkeleton(width: double.infinity, height: 6, borderRadius: 4),
            SizedBox(height: 16),
            Row(
              children: [
                GlassSkeleton(width: 52, height: 52, borderRadius: 12),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GlassSkeleton(width: 150, height: 13, borderRadius: 6),
                      SizedBox(height: 6),
                      GlassSkeleton(width: 90, height: 11, borderRadius: 6),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GlassSkeleton(width: 100, height: 16, borderRadius: 6),
                GlassSkeleton(width: 110, height: 34, borderRadius: 12),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.grey[500]),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _loadOrders,
              child: const Text('RETRY'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final bool hasSearch = _searchQuery.trim().isNotEmpty;
    final String title = hasSearch
        ? 'No matching orders found'
        : _orders.isEmpty
            ? 'No orders placed yet'
            : 'No $_statusFilter orders';
    final String subtitle = hasSearch
        ? 'Try searching with a different Order # or product name.'
        : _orders.isEmpty
            ? 'When you place an order, it will appear here.'
            : 'You currently have no orders in the $_statusFilter status.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const GlassSurface(
              borderRadius: 28,
              padding: EdgeInsets.all(20),
              child: Icon(Icons.inventory_2_outlined,
                  size: 44, color: Colors.black87),
            ),
            const SizedBox(height: 16),
            Text(title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: Colors.grey[500])),
            const SizedBox(height: 20),
            if (hasSearch || _statusFilter != 'All')
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.black,
                  side: const BorderSide(color: Colors.black),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _statusFilter = 'All';
                  });
                },
                child: const Text('SHOW ALL ORDERS',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
              )
            else if (widget.onContinueShopping != null)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: widget.onContinueShopping,
                child: const Text('CONTINUE SHOPPING',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final String orderId = (order['_id'] ?? '').toString();
    final String shortId = orderId.length > 8
        ? orderId.substring(orderId.length - 8).toUpperCase()
        : orderId;
    final String status = (order['status'] ?? 'Pending').toString();
    final List items = (order['items'] is List) ? order['items'] : [];
    final num total = (order['totalAmount'] as num?) ?? 0;
    final String createdAt = (order['createdAt'] ?? '').toString();
    final String dateLabel =
        createdAt.length >= 10 ? createdAt.substring(0, 10) : '';
    final String cancelStatus =
        (order['cancellation'] is Map ? order['cancellation']['status'] : 'none')
            .toString();

    final int step = status == 'Pending'
        ? 1
        : status == 'Confirmed'
            ? 2
            : status == 'Processing'
                ? 3
                : status == 'Shipped'
                    ? 4
                    : status == 'Delivered'
                        ? 5
                        : 0;

    final bool canCancel = _isEligibleToCancel(order);
    final bool isShipped = status == 'Shipped';

    return GlassTapScale(
      onTap: () => _openOrderDetails(order),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.black.withValues(alpha: 0.07)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Section: Order #, Date, Status Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Order #$shortId',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 14.5),
                    ),
                    if (dateLabel.isNotEmpty)
                      Text(
                        'Placed on $dateLabel',
                        style:
                            TextStyle(fontSize: 11, color: Colors.grey[500]),
                      ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: status == 'Cancelled'
                            ? const Color(0xFFF3F3F5)
                            : Colors.black,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status.toUpperCase(),
                        style: TextStyle(
                          color: status == 'Cancelled'
                              ? Colors.black87
                              : Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    if (cancelStatus == 'requested' ||
                        cancelStatus == 'whatsapp_request')
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          cancelStatus == 'requested'
                              ? 'Cancellation Requested'
                              : 'WhatsApp Review Pending',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[700],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),

            // 5-Step Progress Timeline OR Cancelled Banner
            const SizedBox(height: 12),
            if (status == 'Cancelled')
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Order Cancelled${(order['cancellation']?['reason'] ?? '').toString().isNotEmpty ? ' • ${order['cancellation']['reason']}' : ''}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey[700],
                  ),
                ),
              )
            else
              Row(
                children: [
                  _buildProgressBar('Pending', step >= 1),
                  const SizedBox(width: 4),
                  _buildProgressBar('Confirmed', step >= 2),
                  const SizedBox(width: 4),
                  _buildProgressBar('Packing', step >= 3),
                  const SizedBox(width: 4),
                  _buildProgressBar('Shipped', step >= 4),
                  const SizedBox(width: 4),
                  _buildProgressBar('Delivered', step >= 5),
                ],
              ),

            const Divider(height: 22),

            // Product Section (up to 2 items + "+ X more")
            ...items.take(2).map((item) {
              final String image = (item['image'] ?? '').toString();
              final num itemPrice =
                  (item['discountPrice'] ?? item['price'] ?? 0) as num;
              final int qty = (item['quantity'] as num?)?.toInt() ?? 1;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: image.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: image,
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Qty: $qty • LKR ${itemPrice.toStringAsFixed(0)}',
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey[500]),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (items.length > 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '+ ${items.length - 2} more item(s)',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

            const Divider(height: 16),

            // Bottom Section: Total + Smart Contextual Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Amount',
                      style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                    ),
                    Text(
                      'LKR ${total.toStringAsFixed(0)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ],
                ),
                Row(
                  children: [
                    if (canCancel) ...[
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.black,
                          side: const BorderSide(color: Colors.black),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _openOrderDetails(order,
                            openCancelImmediately: true),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (isShipped) ...[
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.black,
                          side: BorderSide(
                              color: Colors.black.withValues(alpha: 0.2)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _openOrderDetails(order),
                        child: const Text(
                          'Details',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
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
                        child: const Text(
                          'Track Order →',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ] else
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _openOrderDetails(order),
                        child: const Text(
                          'View Details →',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(String label, bool active) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 4,
            decoration: BoxDecoration(
              color: active ? Colors.black : const Color(0xFFE5E5E7),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.bold,
              color: active ? Colors.black : Colors.grey[400],
            ),
          ),
        ],
      ),
    );
  }
}
