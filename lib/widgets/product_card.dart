// lib/widgets/product_card.dart
import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/wishlist_provider.dart';
import '../screens/login_screen.dart';
import '../screens/product_detail_screen.dart';
import 'liquid_glass.dart';

class ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final String? categoryOverride;

  const ProductCard({super.key, required this.product, this.categoryOverride});

  @override
  Widget build(BuildContext context) {
    final num regularPrice = (product['price'] as num?) ?? 0;
    final bool hasDiscount =
        product['discountPrice'] is num &&
        (product['discountPrice'] as num) > 0 &&
        (product['discountPrice'] as num) < regularPrice;
    final num displayPrice = hasDiscount
        ? (product['discountPrice'] as num)
        : regularPrice;
    final int discountPercent = hasDiscount && regularPrice > 0
        ? (((regularPrice - displayPrice) / regularPrice) * 100).round()
        : 0;

    final List images = (product['images'] is List) ? product['images'] : [];
    final String imageUrl = images.isNotEmpty
        ? (images[0] ?? '').toString()
        : '';
    final String categoryName =
        categoryOverride ??
        (product['category'] is Map
            ? (product['category']['name'] ?? '').toString()
            : '');

    final List<String> sizes = [];
    if (product['variants'] is List) {
      for (final v in product['variants']) {
        if (v is Map) {
          final s = (v['size'] ?? '').toString().trim();
          if (s.isNotEmpty && !sizes.contains(s)) {
            sizes.add(s);
          }
        }
      }
    }

    return GlassTapScale(
      onTap: () {
        Navigator.push(
          context,
          glassRoute(ProductDetailScreen(product: product)),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black.withValues(alpha: 0.07)),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image + Monochrome Glass Badges
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: const Color(0xFFF6F6F7),
                    child: imageUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: imageUrl,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            placeholder: (context, url) =>
                                Container(color: const Color(0xFFF3F3F5)),
                            errorWidget: (context, url, error) => Container(
                              color: const Color(0xFFF3F3F5),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.image_outlined,
                                color: Colors.black26,
                              ),
                            ),
                          )
                        : Container(
                            color: const Color(0xFFF3F3F5),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.image_outlined,
                              color: Colors.black26,
                            ),
                          ),
                  ),
                  if (discountPercent > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: GlassSurface(
                        dark: true,
                        blur: 10,
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        child: Text(
                          '-$discountPercent% OFF',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Consumer<WishlistProvider>(
                      builder: (context, wishlist, _) {
                        final String prodId = (product['_id'] ?? '').toString();
                        final bool isSaved = wishlist.isInWishlist(prodId);
                        return GestureDetector(
                          onTap: () {
                            final auth = Provider.of<AuthProvider>(
                              context,
                              listen: false,
                            );
                            if (!auth.isLoggedIn) {
                              Navigator.push(
                                context,
                                glassRoute(const LoginScreen()),
                              );
                              return;
                            }
                            wishlist.toggleWishlist(product);
                          },
                          child: GlassSurface(
                            blur: 12,
                            borderRadius: 20,
                            opacity: 0.85,
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              isSaved ? Icons.favorite : Icons.favorite_border,
                              size: 14,
                              color: Colors.black,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            // Product Info
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    categoryName.isNotEmpty
                        ? categoryName.toUpperCase()
                        : 'LUMOS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9,
                      color: Colors.grey[500],
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    (product['name'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'LKR ${displayPrice.toStringAsFixed(0)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                              ),
                            ),
                            if (hasDiscount)
                              Text(
                                'LKR ${regularPrice.toStringAsFixed(0)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey[400],
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.black.withValues(alpha: 0.75),
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_forward,
                          size: 13,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                  if (sizes.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        ...sizes
                            .take(3)
                            .map(
                              (s) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5F5F7),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: Colors.black.withValues(alpha: 0.06),
                                  ),
                                ),
                                child: Text(
                                  s,
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    color: Colors.grey[700],
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        if (sizes.length > 3)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F5F7),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '+${sizes.length - 3}',
                              style: TextStyle(
                                fontSize: 8.5,
                                color: Colors.grey[700],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
