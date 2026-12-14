// lib/main.dart
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/wishlist_provider.dart';
import 'services/api_service.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/product_card.dart';
import 'screens/product_detail_screen.dart';
import 'screens/cart_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/search_screen.dart';
import 'screens/my_orders_screen.dart';
import 'screens/account_screen.dart';
import 'screens/startup_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = FlutterError.presentError;
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    debugPrint('Uncaught platform error: $error');
    return true;
  };

  ErrorWidget.builder = (details) {
    final message = kDebugMode
        ? details.exceptionAsString()
        : 'Something went wrong while displaying this screen.';
    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.black87,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  };

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProxyProvider<AuthProvider, CartProvider>(
          create: (_) => CartProvider(),
          update: (_, auth, cart) {
            final provider = cart ?? CartProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              provider.syncWithAuth(auth.token);
            });
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, WishlistProvider>(
          create: (_) => WishlistProvider(),
          update: (_, auth, wishlist) {
            final provider = wishlist ?? WishlistProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              provider.syncWithAuth(auth.token);
            });
            return provider;
          },
        ),
      ],
      child: const LumosStoreApp(),
    ),
  );
}

class LumosStoreApp extends StatelessWidget {
  const LumosStoreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Lumos Store',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFF7F7F8),
        colorScheme: const ColorScheme.light(
          primary: Colors.black,
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: Colors.black,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        useMaterial3: true,
      ),
      home: const StartupGate(child: MainNavigationScreen()),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  String? _selectedShopCategory;
  String? _searchQuery;

  void _navigateToShopCategory(String categoryName) {
    setState(() {
      _selectedShopCategory = categoryName;
      _searchQuery = null;
      _currentIndex = 1;
    });
  }

  void _navigateToShopSearch(String query) {
    setState(() {
      _searchQuery = query;
      _selectedShopCategory = 'All';
      _currentIndex = 1;
    });
  }

  void _navigateToShop() {
    setState(() {
      _selectedShopCategory = 'All';
      _searchQuery = null;
      _currentIndex = 1;
    });
  }

  void _navigateToOrders() {
    setState(() {
      _selectedShopCategory = null;
      _searchQuery = null;
      _currentIndex = 3;
    });
  }

  void _openSearchOverlay() {
    Navigator.push(
      context,
      glassRoute(
        SearchScreen(
          onCategorySelected: _navigateToShopCategory,
          onSearchSubmitted: _navigateToShopSearch,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      HomeScreen(
        onCategoryTap: _navigateToShopCategory,
        onSearchTap: _navigateToShopSearch,
        onShopTap: _navigateToShop,
        onTrackTap: _navigateToOrders,
      ),
      ShopScreen(
        initialCategory: _selectedShopCategory,
        initialSearchQuery: _searchQuery,
      ),
      CartScreen(showAppBar: false, onExploreShop: _navigateToShop),
      MyOrdersScreen(showAppBar: false, onContinueShopping: _navigateToShop),
      const AccountScreen(),
    ];

    const List<String> tabTitles = ['', 'SHOP', 'CART', 'MY ORDERS', 'PROFILE'];
    final bool showTitleHeader = _currentIndex != 0;

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: _currentIndex == 4,
      appBar: AppBar(
        backgroundColor: _currentIndex == 4
            ? Colors.transparent
            : Colors.white.withValues(alpha: 0.88),
        foregroundColor: _currentIndex == 4 ? Colors.white : Colors.black,
        systemOverlayStyle: _currentIndex == 4
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        surfaceTintColor: Colors.transparent,
        titleSpacing: showTitleHeader ? NavigationToolbar.kMiddleSpacing : 16,
        centerTitle: showTitleHeader,
        title: showTitleHeader
            ? Text(
                tabTitles[_currentIndex],
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                  fontSize: 16,
                ),
              )
            : GlassTapScale(
                onTap: _openSearchOverlay,
                child: GlassSurface(
                  borderRadius: 16,
                  opacity: 0.72,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 18, color: Colors.grey[700]),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Search products, categories...',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        actions: [
          Consumer<CartProvider>(
            builder: (context, cart, child) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.shopping_bag_outlined),
                      onPressed: () {
                        Navigator.push(context, glassRoute(const CartScreen()));
                      },
                    ),
                    if (cart.cartCount > 0)
                      Positioned(
                        right: 7,
                        top: 7,
                        child: IgnorePointer(
                          child: AnimatedScale(
                            scale: cart.cartCount > 0 ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.black,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 16,
                                minHeight: 16,
                              ),
                              child: Text(
                                '${cart.cartCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: KeyedSubtree(
          key: ValueKey(_currentIndex),
          child: screens[_currentIndex],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: GlassSurface(
            borderRadius: 26,
            opacity: 0.86,
            blur: 22,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Consumer<CartProvider>(
              builder: (context, cart, _) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNavItem(
                      index: 0,
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      label: 'Home',
                    ),
                    _buildNavItem(
                      index: 1,
                      icon: Icons.grid_view_outlined,
                      activeIcon: Icons.grid_view_rounded,
                      label: 'Shop',
                    ),
                    _buildNavItem(
                      index: 2,
                      icon: Icons.shopping_bag_outlined,
                      activeIcon: Icons.shopping_bag_rounded,
                      label: 'Cart',
                      badgeCount: cart.cartCount,
                    ),
                    _buildNavItem(
                      index: 3,
                      icon: Icons.inventory_2_outlined,
                      activeIcon: Icons.inventory_2_rounded,
                      label: 'Orders',
                    ),
                    _buildNavItem(
                      index: 4,
                      icon: Icons.person_outline,
                      activeIcon: Icons.person_rounded,
                      label: 'Profile',
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    int badgeCount = 0,
  }) {
    final bool selected = _currentIndex == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() {
            if (index != 1) {
              _selectedShopCategory = null;
              _searchQuery = null;
            }
            _currentIndex = index;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? Colors.black.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    selected ? activeIcon : icon,
                    size: 21,
                    color: selected ? Colors.black : Colors.grey[500],
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -8,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        constraints: const BoxConstraints(minWidth: 15),
                        child: Text(
                          '$badgeCount',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                  color: selected ? Colors.black : Colors.grey[500],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onShopTap;

  const _HomeErrorView({
    required this.message,
    required this.onRetry,
    required this.onShopTap,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_outlined,
                  size: 30,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'THE STORE IS OUT OF REACH',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: onRetry,
                  child: const Text(
                    'TRY AGAIN',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    side: BorderSide(
                      color: Colors.black.withValues(alpha: 0.16),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: onShopTap,
                  child: const Text(
                    'BROWSE SHOP',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final Function(String) onCategoryTap;
  final Function(String) onSearchTap;
  final VoidCallback onShopTap;
  final VoidCallback onTrackTap;

  const HomeScreen({
    super.key,
    required this.onCategoryTap,
    required this.onSearchTap,
    required this.onShopTap,
    required this.onTrackTap,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<Map<String, dynamic>> _homeData;
  final PageController _bannerController = PageController();
  Timer? _bannerTimer;
  int _currentBannerIndex = 0;
  int _bannerCount = 0;

  @override
  void initState() {
    super.initState();
    _homeData = ApiService.fetchHomeData();
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || _bannerCount <= 1 || !_bannerController.hasClients) {
        return;
      }
      final nextIndex = (_currentBannerIndex + 1) % _bannerCount;
      _bannerController.animateToPage(
        nextIndex,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  void _reloadHome() {
    setState(() {
      _homeData = ApiService.fetchHomeData();
    });
  }

  void _handleBannerTap(
    Map<String, dynamic> banner,
    List categories,
    List allHomeProducts,
  ) {
    final String rawLink = (banner['link'] ?? '').toString().trim();
    if (rawLink.isEmpty) return;

    final Uri? uri = Uri.tryParse(rawLink);
    if (uri == null) return;

    final String path = uri.path.toLowerCase();
    final String? catParam = uri.queryParameters['category'];
    final String? searchParam = uri.queryParameters['search'];

    if (catParam != null && catParam.isNotEmpty) {
      String matchedCategory = catParam;
      for (final c in categories) {
        if (c is Map) {
          final name = (c['name'] ?? '').toString();
          final slug = (c['slug'] ?? '').toString();
          if (name.toLowerCase() == catParam.toLowerCase() ||
              slug.toLowerCase() == catParam.toLowerCase()) {
            matchedCategory = name;
            break;
          }
        }
      }
      widget.onCategoryTap(matchedCategory);
      return;
    }

    if (searchParam != null && searchParam.isNotEmpty) {
      widget.onSearchTap(searchParam);
      return;
    }

    if (path.startsWith('/products/')) {
      final String slugOrId = path
          .replaceFirst('/products/', '')
          .split('/')
          .first;
      for (final p in allHomeProducts) {
        if (p is Map<String, dynamic> &&
            (p['slug']?.toString().toLowerCase() == slugOrId ||
                p['_id']?.toString().toLowerCase() == slugOrId)) {
          Navigator.push(context, glassRoute(ProductDetailScreen(product: p)));
          return;
        }
      }
      widget.onSearchTap(slugOrId.replaceAll('-', ' '));
      return;
    }

    if (path == '/products' || path == '/shop') {
      widget.onShopTap();
      return;
    }

    if (path.contains('track')) {
      widget.onTrackTap();
      return;
    }

    if (path.contains('cart')) {
      Navigator.push(context, glassRoute(const CartScreen()));
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _homeData,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 100,
                    height: 100,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 20),
                const CircularProgressIndicator(color: Colors.black),
              ],
            ),
          );
        } else if (snapshot.hasError) {
          return _HomeErrorView(
            message: snapshot.error is ApiException
                ? snapshot.error.toString()
                : 'We could not load the store right now. Please try again.',
            onRetry: _reloadHome,
            onShopTap: widget.onShopTap,
          );
        } else if (!snapshot.hasData) {
          return _HomeErrorView(
            message: 'The store is not available right now. Please try again.',
            onRetry: _reloadHome,
            onShopTap: widget.onShopTap,
          );
        }

        final data = snapshot.data!;
        final List banners = data['banners'] ?? [];
        _bannerCount = banners.length;
        final List categories = data['categories'] ?? [];
        final List flashOffers = data['flashOffers'] ?? [];
        final List bestSellers = data['bestSellers'] ?? [];
        final List newArrivals = data['newArrivals'] ?? [];

        return RefreshIndicator(
          color: Colors.black,
          onRefresh: () async {
            setState(() {
              _homeData = ApiService.fetchHomeData();
            });
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 108),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Rounded Hero Banner Slideshow with Glass Counter
                if (banners.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: SizedBox(
                        height: 210,
                        child: Stack(
                          children: [
                            PageView.builder(
                              controller: _bannerController,
                              itemCount: banners.length,
                              onPageChanged: (index) {
                                setState(() => _currentBannerIndex = index);
                              },
                              itemBuilder: (context, index) {
                                final banner = banners[index];
                                final bannerImage = (banner['image'] ?? '')
                                    .toString();
                                return GestureDetector(
                                  onTap: () =>
                                      _handleBannerTap(banner, categories, [
                                        ...flashOffers,
                                        ...bestSellers,
                                        ...newArrivals,
                                      ]),
                                  child: bannerImage.isEmpty
                                      ? Container(
                                          color: Colors.black12,
                                          alignment: Alignment.center,
                                          child: const Icon(
                                            Icons.image_outlined,
                                            color: Colors.black38,
                                          ),
                                        )
                                      : CachedNetworkImage(
                                          imageUrl: bannerImage,
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                          placeholder: (context, url) =>
                                              const GlassSkeleton(height: 210),
                                          errorWidget: (context, url, error) =>
                                              Container(
                                                color: Colors.black12,
                                                alignment: Alignment.center,
                                                child: const Icon(
                                                  Icons.image_outlined,
                                                  color: Colors.black38,
                                                ),
                                              ),
                                        ),
                                );
                              },
                            ),
                            Positioned(
                              bottom: 12,
                              right: 12,
                              child: GlassSurface(
                                dark: true,
                                blur: 12,
                                borderRadius: 20,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                child: Text(
                                  '${(_currentBannerIndex < banners.length ? _currentBannerIndex : 0) + 1} / ${banners.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                const SizedBox(height: 24),

                // 2. Category Carousel
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'CATEGORIES',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          letterSpacing: 1.2,
                        ),
                      ),
                      GestureDetector(
                        onTap: widget.onShopTap,
                        child: Text(
                          'See all →',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[600],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 102,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: categories.length,
                    itemBuilder: (context, index) {
                      final cat = categories[index];
                      final categoryImage = (cat['image'] ?? '').toString();
                      return GlassTapScale(
                        onTap: () => widget.onCategoryTap(
                          (cat['name'] ?? '').toString(),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 14),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.black.withValues(alpha: 0.12),
                                  ),
                                ),
                                child: CircleAvatar(
                                  radius: 30,
                                  backgroundColor: Colors.white,
                                  backgroundImage: categoryImage.isEmpty
                                      ? null
                                      : CachedNetworkImageProvider(
                                          categoryImage,
                                        ),
                                  child: categoryImage.isEmpty
                                      ? const Icon(
                                          Icons.category_outlined,
                                          size: 22,
                                          color: Colors.black45,
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                (cat['name'] ?? '').toString(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // 3. Flash Offers Horizontal List (Monochrome)
                if (flashOffers.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'FLASH OFFERS',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 1.2,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildHorizontalProductList(flashOffers),
                ],

                // 4. Best Sellers Horizontal List
                if (bestSellers.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'BEST SELLERS',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildHorizontalProductList(bestSellers),
                ],

                const SizedBox(height: 24),

                // 5. New Arrivals Grid
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'NEW ARRIVALS',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.65,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: newArrivals.length,
                  itemBuilder: (context, index) =>
                      ProductCard(product: newArrivals[index]),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHorizontalProductList(List items) {
    return SizedBox(
      height: 265,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        itemBuilder: (context, index) {
          return Container(
            width: 168,
            margin: const EdgeInsets.only(right: 12),
            child: ProductCard(product: items[index]),
          );
        },
      ),
    );
  }
}
