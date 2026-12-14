// lib/screens/shop_screen.dart
import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../widgets/product_card.dart';

class ShopScreen extends StatefulWidget {
  final String? initialCategory;
  final String? initialSearchQuery;

  const ShopScreen({super.key, this.initialCategory, this.initialSearchQuery});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  List<dynamic> _allProducts = [];
  List<dynamic> _categories = [];
  bool _loading = true;
  String? _loadError;

  late final TextEditingController _searchController;
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _searchQuery = widget.initialSearchQuery ?? '';
    _searchController = TextEditingController(text: _searchQuery);
    if (widget.initialCategory != null) {
      _selectedCategory = widget.initialCategory!;
    }
    _loadShopData();
  }

  @override
  void didUpdateWidget(covariant ShopScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != oldWidget.initialCategory) {
      setState(() {
        _selectedCategory = widget.initialCategory ?? 'All';
      });
    }
    if (widget.initialSearchQuery != oldWidget.initialSearchQuery) {
      setState(() {
        _searchQuery = widget.initialSearchQuery ?? '';
        _searchController.text = _searchQuery;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadShopData() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final catalog = await ApiService.fetchShopCatalog();
      if (mounted) {
        setState(() {
          _allProducts = catalog['products'] as List<dynamic>;
          _categories = catalog['categories'] as List<dynamic>;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = e is ApiException
              ? e.message
              : 'Failed to load store products. Please try again.';
        });
      }
    }
  }

  // Safely resolve category name whether populated as Map or unpopulated String ID
  String _getCategoryName(dynamic prod) {
    final cat = prod['category'];
    if (cat is Map) {
      return (cat['name'] ?? '').toString();
    }
    if (cat is String) {
      for (var c in _categories) {
        if (c is Map && c['_id'] == cat) {
          return (c['name'] ?? '').toString();
        }
      }
    }
    return '';
  }

  List<dynamic> get _filteredProducts {
    return _allProducts.where((prod) {
      if (prod is! Map) return false;
      final String name = (prod['name'] ?? '').toString().toLowerCase();
      final String catName = _getCategoryName(prod);
      final matchesSearch = name.contains(_searchQuery.toLowerCase());
      final matchesCat =
          _selectedCategory == 'All' || catName == _selectedCategory;
      return matchesSearch && matchesCat;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final displayedProducts = _filteredProducts;

    return Column(
      children: [
        // Search Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _searchQuery = val),
            decoration: InputDecoration(
              hintText: 'Search perfumes, cosmetics...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.grey,
                      ),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.grey[100],
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),

        // Category Filter Chips
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('All'),
                  selected: _selectedCategory == 'All',
                  selectedColor: Colors.black,
                  labelStyle: TextStyle(
                    color: _selectedCategory == 'All'
                        ? Colors.white
                        : Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                  onSelected: (_) => setState(() => _selectedCategory = 'All'),
                ),
              ),
              ..._categories.map((cat) {
                final String catName = (cat is Map ? cat['name'] : '') ?? '';
                final bool isSelected = _selectedCategory == catName;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(catName),
                    selected: isSelected,
                    selectedColor: Colors.black,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : Colors.black,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) =>
                        setState(() => _selectedCategory = catName),
                  ),
                );
              }),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Products Grid
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.black),
                )
              : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          size: 44,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _loadError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey[700]),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: _loadShopData,
                          child: const Text('TRY AGAIN'),
                        ),
                      ],
                    ),
                  ),
                )
              : displayedProducts.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.search_off, size: 50, color: Colors.grey[300]),
                      const SizedBox(height: 10),
                      Text(
                        'No matching products found',
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadShopData,
                  child: GridView.builder(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      108 + MediaQuery.of(context).viewPadding.bottom,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.66,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                    itemCount: displayedProducts.length,
                    itemBuilder: (context, index) {
                      final prod = displayedProducts[index];
                      return ProductCard(
                        product: prod,
                        categoryOverride: _getCategoryName(prod),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
