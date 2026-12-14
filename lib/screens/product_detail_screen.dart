// lib/screens/product_detail_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/wishlist_provider.dart';
import '../services/api_service.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/product_card.dart';
import 'checkout_screen.dart';
import 'login_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final Map<String, dynamic> product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int _quantity = 1;
  int _activeImageIndex = 0;
  int _activeTab = 0; // 0: Description, 1: Specifications, 2: Shipping
  bool _justAdded = false;

  late List<dynamic> _variants;
  late List<String> _availableSizes;
  late List<String> _availableColors;

  String _selectedSize = '';
  String _selectedColor = '';

  List<dynamic> _relatedProducts = [];
  bool _loadingRelated = true;

  @override
  void initState() {
    super.initState();
    _variants = widget.product['variants'] ?? [];

    _availableSizes = _variants
        .map((v) => v['size']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    _availableColors = _variants
        .map((v) => v['color']?.toString() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    if (_availableSizes.isNotEmpty) _selectedSize = _availableSizes[0];
    if (_availableColors.isNotEmpty) _selectedColor = _availableColors[0];

    _loadRelatedProducts();
  }

  Future<void> _loadRelatedProducts() async {
    try {
      final all = await ApiService.fetchAllProducts();
      final currentId = widget.product['_id']?.toString() ?? '';
      final currentCatId = widget.product['category'] is Map
          ? widget.product['category']['_id']?.toString()
          : widget.product['category']?.toString();

      final related = all.where((p) {
        if (p is! Map) return false;
        if (p['_id']?.toString() == currentId) return false;
        if (currentCatId == null || currentCatId.isEmpty) return true;
        final catId = p['category'] is Map
            ? p['category']['_id']?.toString()
            : p['category']?.toString();
        return catId == currentCatId;
      }).take(6).toList();

      if (mounted) {
        setState(() {
          _relatedProducts = related;
          _loadingRelated = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRelated = false);
    }
  }

  Map<String, dynamic>? get _selectedVariant {
    if (_variants.isEmpty) return null;
    for (final v in _variants) {
      final sizeMatch = _selectedSize.isEmpty || v['size'] == _selectedSize;
      final colorMatch = _selectedColor.isEmpty || v['color'] == _selectedColor;
      if (sizeMatch && colorMatch) return v;
    }
    return _variants[0];
  }

  void _openImageZoomModal(List images, int initialIndex) {
    if (images.isEmpty) return;
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            PageView.builder(
              controller: PageController(initialPage: initialIndex),
              itemCount: images.length,
              itemBuilder: (context, index) {
                return InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Center(
                    child: CachedNetworkImage(
                      imageUrl: images[index],
                      fit: BoxFit.contain,
                    ),
                  ),
                );
              },
            ),
            Positioned(
              top: 44,
              right: 16,
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const GlassSurface(
                  dark: true,
                  borderRadius: 24,
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.close, color: Colors.white, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addSelectedToCart(
    Map<String, dynamic> prod,
    Map<String, dynamic>? activeVariant,
    double currentPrice,
    double? currentDiscountPrice,
    List images,
  ) {
    final List<String> variantDetails = [];
    if (activeVariant?['size'] != null &&
        activeVariant!['size'].toString().isNotEmpty) {
      variantDetails.add(activeVariant['size'].toString());
    }
    if (activeVariant?['color'] != null &&
        activeVariant!['color'].toString().isNotEmpty) {
      variantDetails.add(activeVariant['color'].toString());
    }

    final String cartItemName = variantDetails.isNotEmpty
        ? "${prod['name']} (${variantDetails.join(' / ')})"
        : prod['name'];

    final String cartId = activeVariant != null
        ? "${prod['_id']}-${activeVariant['size'] ?? ''}-${activeVariant['color'] ?? ''}"
        : prod['_id'];

    Provider.of<CartProvider>(context, listen: false).addToCart(
      CartItem(
        id: cartId,
        name: cartItemName,
        price: currentPrice,
        discountPrice: currentDiscountPrice,
        image: images.isNotEmpty ? images[0] : '',
      ),
      quantity: _quantity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final prod = widget.product;
    final List images = (prod['images'] is List) ? prod['images'] : [];
    final activeVariant = _selectedVariant;

    final double currentPrice = activeVariant != null
        ? (activeVariant['price'] as num?)?.toDouble() ?? 0
        : (prod['price'] as num?)?.toDouble() ?? 0;

    final double? rawDiscount = activeVariant != null
        ? (activeVariant['discountPrice'] != null
            ? (activeVariant['discountPrice'] as num).toDouble()
            : null)
        : (prod['discountPrice'] != null
            ? (prod['discountPrice'] as num).toDouble()
            : null);

    final bool hasDiscount =
        rawDiscount != null && rawDiscount > 0 && rawDiscount < currentPrice;
    final double? currentDiscountPrice = hasDiscount ? rawDiscount : null;
    final int discountPercent = hasDiscount && currentPrice > 0
        ? (((currentPrice - rawDiscount) / currentPrice) * 100).round()
        : 0;

    final int currentStock = activeVariant != null
        ? (activeVariant['stock'] as num?)?.toInt() ?? 1
        : (prod['stock'] as num?)?.toInt() ?? 1;

    final String brandOrCategory =
        (prod['brand'] is Map ? prod['brand']['name']?.toString().toUpperCase() : null) ??
            (prod['category'] is Map
                ? prod['category']['name']?.toString().toUpperCase()
                : null) ??
            'THE LUMOS STORE';

    final String sku =
        (activeVariant?['sku'] ?? prod['sku'] ?? '').toString().trim();
    final String shortDesc = (prod['shortDescription'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F8),
      extendBody: true,
      appBar: AppBar(
        backgroundColor: Colors.white.withValues(alpha: 0.9),
        surfaceTintColor: Colors.transparent,
        title: Text(
          prod['name'] ?? '',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        actions: [
          Consumer<WishlistProvider>(
            builder: (context, wishlist, _) {
              final prodId = (prod['_id'] ?? '').toString();
              final isSaved = wishlist.isInWishlist(prodId);
              return IconButton(
                icon: Icon(
                  isSaved ? Icons.favorite : Icons.favorite_border,
                  color: Colors.black,
                ),
                onPressed: () {
                  final auth = Provider.of<AuthProvider>(context, listen: false);
                  if (!auth.isLoggedIn) {
                    Navigator.push(context, glassRoute(const LoginScreen()));
                    return;
                  }
                  wishlist.toggleWishlist(prod);
                },
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Zoomable Image Gallery Slider
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  height: 360,
                  color: Colors.white,
                  child: Stack(
                    children: [
                      if (images.isNotEmpty)
                        PageView.builder(
                          itemCount: images.length,
                          onPageChanged: (index) =>
                              setState(() => _activeImageIndex = index),
                          itemBuilder: (context, index) {
                            return GestureDetector(
                              onTap: () => _openImageZoomModal(images, index),
                              child: InteractiveViewer(
                                minScale: 1.0,
                                maxScale: 3.0,
                                child: CachedNetworkImage(
                                  imageUrl: images[index],
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  placeholder: (context, url) =>
                                      Container(color: const Color(0xFFF3F3F5)),
                                ),
                              ),
                            );
                          },
                        )
                      else
                        Container(color: const Color(0xFFF3F3F5)),
                      if (discountPercent > 0)
                        Positioned(
                          top: 14,
                          left: 14,
                          child: GlassSurface(
                            dark: true,
                            blur: 12,
                            borderRadius: 20,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 5),
                            child: Text(
                              '-$discountPercent% OFF',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      if (images.isNotEmpty)
                        Positioned(
                          top: 14,
                          right: 14,
                          child: GestureDetector(
                            onTap: () =>
                                _openImageZoomModal(images, _activeImageIndex),
                            child: const GlassSurface(
                              blur: 12,
                              borderRadius: 20,
                              opacity: 0.82,
                              padding: EdgeInsets.all(8),
                              child: Icon(
                                Icons.zoom_in_rounded,
                                size: 18,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
                      if (images.length > 1)
                        Positioned(
                          bottom: 14,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: GlassSurface(
                              blur: 12,
                              borderRadius: 20,
                              opacity: 0.78,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(
                                  images.length,
                                  (index) => AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 3),
                                    width: _activeImageIndex == index ? 18 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: _activeImageIndex == index
                                          ? Colors.black
                                          : Colors.black26,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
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

            // 2. Main Glass Info Card
            Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          brandOrCategory,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.grey[500],
                            letterSpacing: 1.2,
                          ),
                        ),
                        if (sku.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F5F7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'SKU: $sku',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.grey[700],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      prod['name'] ?? '',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        height: 1.2,
                        color: Colors.black,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Price Row (Monochrome)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          'LKR ${(currentDiscountPrice ?? currentPrice).toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                        if (hasDiscount) ...[
                          const SizedBox(width: 10),
                          Text(
                            'LKR ${currentPrice.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 15,
                              color: Colors.grey[400],
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '-$discountPercent%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Stock Status
                    Text(
                      currentStock > 0
                          ? (currentStock <= 5
                              ? '● Only $currentStock left in stock'
                              : '● In Stock ($currentStock available)')
                          : '○ Out of Stock',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: currentStock > 0 ? Colors.black87 : Colors.grey[500],
                      ),
                    ),

                    if (shortDesc.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        shortDesc,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[600],
                          height: 1.5,
                        ),
                      ),
                    ],

                    // Variant Selectors
                    if (_availableColors.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'COLOR',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey[500],
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _availableColors.map((color) {
                          final isSelected = _selectedColor == color;
                          return ChoiceChip(
                            label: Text(color),
                            selected: isSelected,
                            selectedColor: Colors.black,
                            backgroundColor: const Color(0xFFF6F6F7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.black
                                    : Colors.black.withValues(alpha: 0.08),
                              ),
                            ),
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedColor = color),
                          );
                        }).toList(),
                      ),
                    ],

                    if (_availableSizes.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        'SIZE / OPTION',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey[500],
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _availableSizes.map((size) {
                          final isSelected = _selectedSize == size;
                          return ChoiceChip(
                            label: Text(size),
                            selected: isSelected,
                            selectedColor: Colors.black,
                            backgroundColor: const Color(0xFFF6F6F7),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isSelected
                                    ? Colors.black
                                    : Colors.black.withValues(alpha: 0.08),
                              ),
                            ),
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : Colors.black,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedSize = size),
                          );
                        }).toList(),
                      ),
                    ],

                    const SizedBox(height: 22),

                    // Monochrome Trust Strip
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F7F8),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          _buildTrustItem(Icons.local_shipping_outlined,
                              'Island-wide\nDelivery'),
                          _buildTrustItem(Icons.verified_user_outlined,
                              'Secure Bank\nPayments'),
                          _buildTrustItem(Icons.assignment_return_outlined,
                              'Easy 7-Day\nReturns'),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Tabs (Description | Specifications | Shipping)
                    Container(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                              color: Colors.black.withValues(alpha: 0.08)),
                        ),
                      ),
                      child: Row(
                        children: [
                          _buildTabButton(0, 'Description'),
                          _buildTabButton(1, 'Specifications'),
                          _buildTabButton(2, 'Shipping'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildTabContent(prod, brandOrCategory, sku, currentStock),
                  ],
                ),
              ),
            ),

            // 3. Related Products Section
            if (!_loadingRelated && _relatedProducts.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text(
                  'RELATED PRODUCTS',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              SizedBox(
                height: 265,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _relatedProducts.length,
                  itemBuilder: (context, index) {
                    return Container(
                      width: 168,
                      margin: const EdgeInsets.only(right: 12),
                      child: ProductCard(product: _relatedProducts[index]),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),

      // 4. Floating Liquid Glass Bottom Action Bar
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: GlassSurface(
            borderRadius: 24,
            opacity: 0.88,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                // Quantity Stepper
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F3F5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        constraints:
                            const BoxConstraints(minWidth: 32, minHeight: 38),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.remove, size: 16),
                        onPressed: currentStock > 0 && _quantity > 1
                            ? () => setState(() => _quantity--)
                            : null,
                      ),
                      Text(
                        '$_quantity',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 14),
                      ),
                      IconButton(
                        constraints:
                            const BoxConstraints(minWidth: 32, minHeight: 38),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.add, size: 16),
                        onPressed: currentStock > 0 && _quantity < currentStock
                            ? () => setState(() => _quantity++)
                            : null,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Add to Cart (with animated confirmation)
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.black,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Colors.black, width: 1.4),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: currentStock <= 0
                        ? null
                        : () {
                            _addSelectedToCart(
                              prod,
                              activeVariant,
                              currentPrice,
                              currentDiscountPrice,
                              images,
                            );
                            setState(() => _justAdded = true);
                            Future.delayed(const Duration(milliseconds: 1200),
                                () {
                              if (mounted) setState(() => _justAdded = false);
                            });
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    '$_quantity × ${prod['name']} added to cart'),
                                backgroundColor: Colors.black,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        currentStock <= 0
                            ? 'OUT OF STOCK'
                            : (_justAdded ? 'ADDED ✓' : 'ADD TO CART'),
                        key: ValueKey(_justAdded),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 11),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Buy Now (Solid Black)
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: currentStock <= 0
                        ? null
                        : () {
                            _addSelectedToCart(
                              prod,
                              activeVariant,
                              currentPrice,
                              currentDiscountPrice,
                              images,
                            );
                            Navigator.push(
                              context,
                              glassRoute(const CheckoutScreen()),
                            );
                          },
                    child: const Text(
                      'BUY NOW →',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 11),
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

  Widget _buildTrustItem(IconData icon, String label) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 19, color: Colors.black87),
          const SizedBox(height: 5),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Colors.grey[700],
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(int index, String title) {
    final isActive = _activeTab == index;
    return GestureDetector(
      onTap: () => setState(() => _activeTab = index),
      child: Container(
        padding: const EdgeInsets.only(right: 20, bottom: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? Colors.black : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.w900 : FontWeight.w600,
            color: isActive ? Colors.black : Colors.grey[500],
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent(
    Map<String, dynamic> prod,
    String brandOrCategory,
    String sku,
    int currentStock,
  ) {
    if (_activeTab == 0) {
      return Text(
        (prod['description'] ?? 'No description available.').toString(),
        style: TextStyle(fontSize: 13.5, color: Colors.grey[700], height: 1.65),
      );
    }

    if (_activeTab == 1) {
      final String categoryName =
          (prod['category'] is Map ? prod['category']['name'] : '')
                  ?.toString() ??
              '';
      final String subCategory = (prod['subCategory'] ?? '').toString();
      return Column(
        children: [
          if (brandOrCategory.isNotEmpty)
            _buildSpecRow('Brand / Line', brandOrCategory),
          if (categoryName.isNotEmpty) _buildSpecRow('Category', categoryName),
          if (subCategory.isNotEmpty)
            _buildSpecRow('Sub Category', subCategory),
          if (sku.isNotEmpty) _buildSpecRow('SKU', sku),
          _buildSpecRow('Availability',
              currentStock > 0 ? 'In Stock ($currentStock)' : 'Out of Stock'),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '• Islandwide courier delivery within 2–4 working days.',
          style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.6),
        ),
        const SizedBox(height: 6),
        Text(
          '• Cash on Delivery (COD) and Secure Bank Transfer supported.',
          style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.6),
        ),
        const SizedBox(height: 6),
        Text(
          '• Easy 7-day returns for unused items in original packaging.',
          style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.6),
        ),
      ],
    );
  }

  Widget _buildSpecRow(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(color: Colors.black.withValues(alpha: 0.05))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.grey[500],
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}
