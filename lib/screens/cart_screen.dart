// lib/screens/cart_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../providers/cart_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import 'checkout_screen.dart';

class CartScreen extends StatefulWidget {
  final bool showAppBar;
  final VoidCallback? onExploreShop;

  const CartScreen({
    super.key,
    this.showAppBar = true,
    this.onExploreShop,
  });

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  double _deliveryCharge = 350;
  double _freeDeliveryThreshold = 5000;
  bool _loadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadDeliverySettings();
  }

  Future<void> _loadDeliverySettings() async {
    try {
      final settings = await ApiService.fetchSettings();
      if (mounted) {
        setState(() {
          _deliveryCharge =
              (settings['deliveryCharge'] as num?)?.toDouble() ?? 350;
          _freeDeliveryThreshold =
              (settings['freeDeliveryThreshold'] as num?)?.toDouble() ?? 5000;
          _loadingSettings = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSettings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = Consumer<CartProvider>(
      builder: (context, cart, child) {
        if (cart.isSyncing && cart.items.isEmpty) {
          return const Center(
              child: CircularProgressIndicator(color: Colors.black));
        }

        if (cart.items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const GlassSurface(
                    borderRadius: 32,
                    padding: EdgeInsets.all(22),
                    child: Icon(
                      Icons.shopping_bag_outlined,
                      size: 48,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Your Cart is Empty',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Looks like you haven\'t added anything to your cart yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 24),
                  GlassTapScale(
                    onTap: () {
                      if (widget.onExploreShop != null) {
                        widget.onExploreShop!();
                      } else if (Navigator.canPop(context)) {
                        Navigator.pop(context);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 28, vertical: 15),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text(
                        'CONTINUE SHOPPING',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final double subtotal = cart.cartTotal;
        final bool isFreeShipping = subtotal >= _freeDeliveryThreshold;
        final double currentDelivery = isFreeShipping ? 0 : _deliveryCharge;
        final double grandTotal = subtotal + currentDelivery;

        return Column(
          children: [
            // Monochrome Free Shipping Progress Banner
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: GlassSurface(
                dark: isFreeShipping,
                borderRadius: 16,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isFreeShipping
                          ? Icons.check_circle_outline
                          : Icons.local_shipping_outlined,
                      size: 16,
                      color: isFreeShipping ? Colors.white : Colors.black87,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isFreeShipping
                            ? 'FREE ISLANDWIDE SHIPPING UNLOCKED'
                            : 'Add LKR ${(_freeDeliveryThreshold - subtotal).toStringAsFixed(0)} more for FREE shipping',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: isFreeShipping ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Cart Items List
            Expanded(
              child: RefreshIndicator(
                color: Colors.black,
                onRefresh: cart.refreshCart,
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    10,
                    16,
                    widget.showAppBar ? 20 : 12,
                  ),
                  itemCount: cart.items.length,
                  itemBuilder: (context, index) {
                    final item = cart.items[index];
                    final double itemUnitPrice =
                        item.discountPrice ?? item.price;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: Colors.black.withValues(alpha: 0.06)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: item.image.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: item.image,
                                    width: 76,
                                    height: 76,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 76,
                                    height: 76,
                                    color: const Color(0xFFF3F3F5),
                                  ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'LKR ${itemUnitPrice.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF3F3F5),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () => cart.updateQuantity(
                                                item.id, item.quantity - 1),
                                            child: const Padding(
                                              padding: EdgeInsets.symmetric(
                                                  horizontal: 9, vertical: 5),
                                              child:
                                                  Icon(Icons.remove, size: 15),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6),
                                            child: Text(
                                              '${item.quantity}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 13),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () => cart.updateQuantity(
                                                item.id, item.quantity + 1),
                                            child: const Padding(
                                              padding: EdgeInsets.symmetric(
                                                  horizontal: 9, vertical: 5),
                                              child: Icon(Icons.add, size: 15),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      icon: Icon(Icons.delete_outline,
                                          size: 20, color: Colors.grey[500]),
                                      onPressed: () =>
                                          cart.removeFromCart(item.id),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),

            // Floating Glass Checkout Summary Card
            Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                4,
                14,
                widget.showAppBar ? 14 : 96,
              ),
              child: GlassSurface(
                borderRadius: 24,
                opacity: 0.9,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Subtotal',
                            style: TextStyle(
                                color: Colors.grey[600], fontSize: 13)),
                        Text(
                          'LKR ${subtotal.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Delivery Fee',
                            style: TextStyle(
                                color: Colors.grey[600], fontSize: 13)),
                        Text(
                          _loadingSettings
                              ? '...'
                              : (isFreeShipping
                                  ? 'FREE'
                                  : 'LKR ${currentDelivery.toStringAsFixed(0)}'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: Colors.black,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Grand Total',
                          style: TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15.5),
                        ),
                        Text(
                          'LKR ${grandTotal.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 17.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GlassTapScale(
                      onTap: () {
                        Navigator.push(
                          context,
                          glassRoute(const CheckoutScreen()),
                        );
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'PROCEED TO CHECKOUT →',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );

    if (!widget.showAppBar) {
      return body;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'SHOPPING CART',
          style: TextStyle(
              fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        centerTitle: true,
      ),
      body: body,
    );
  }
}
