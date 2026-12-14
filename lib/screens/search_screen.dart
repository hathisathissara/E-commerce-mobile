// lib/screens/search_screen.dart
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/api_service.dart';
import 'product_detail_screen.dart';

class SearchScreen extends StatefulWidget {
  final Function(String categoryName) onCategorySelected;
  final Function(String query) onSearchSubmitted;

  const SearchScreen({
    super.key,
    required this.onCategorySelected,
    required this.onSearchSubmitted,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;

  String _query = '';
  List<dynamic> _products = [];
  List<dynamic> _categories = [];
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();

    if (value.trim().isEmpty) {
      setState(() {
        _products = [];
        _categories = [];
        _loading = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () {
      _performSearch(value);
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() => _loading = true);
    try {
      final data = await ApiService.searchProducts(query);
      if (mounted) {
        setState(() {
          _products = data['products'] ?? [];
          _categories = data['categories'] ?? [];
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _products = [];
          _categories = [];
          _loading = false;
        });
      }
    }
  }

  void _submitSearch() {
    final trimmed = _query.trim();
    if (trimmed.isNotEmpty) {
      Navigator.pop(context);
      widget.onSearchSubmitted(trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = _query.trim().isNotEmpty;
    final hasResults = _products.isNotEmpty || _categories.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        title: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onQueryChanged,
                onSubmitted: (_) => _submitSearch(),
                decoration: InputDecoration(
                  hintText: 'Search products, categories...',
                  hintStyle: TextStyle(color: Colors.grey[400], fontSize: 14),
                  prefixIcon: const Icon(Icons.search, color: Colors.black, size: 20),
                  suffixIcon: hasQuery
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                          onPressed: () {
                            _controller.clear();
                            _onQueryChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.grey[100],
                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.black87, width: 1.5),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.black87, width: 1.5),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.black, width: 2),
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
      body: !hasQuery
          ? Center(
              child: Text(
                'Type to search perfumes, cosmetics & more',
                style: TextStyle(color: Colors.grey[400], fontSize: 13),
              ),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator(color: Colors.black))
              : !hasResults
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off, size: 48, color: Colors.grey[300]),
                            const SizedBox(height: 12),
                            Text(
                              'No results found for "${_query.trim()}"',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey[600], fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_categories.isNotEmpty) ...[
                          Text(
                            'CATEGORIES',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.grey[500],
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _categories.map((cat) {
                              final name = (cat['name'] ?? '').toString();
                              return ActionChip(
                                label: Text(
                                  name,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                                backgroundColor: Colors.grey[100],
                                onPressed: () {
                                  Navigator.pop(context);
                                  widget.onCategorySelected(name);
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 20),
                        ],
                        if (_products.isNotEmpty) ...[
                          Text(
                            'PRODUCTS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.grey[500],
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ..._products.map((prod) {
                            final List images = (prod['images'] is List) ? prod['images'] : [];
                            final bool hasDiscount =
                                prod['discountPrice'] is num && (prod['discountPrice'] as num) > 0;
                            final num price = hasDiscount
                                ? prod['discountPrice']
                                : (prod['price'] as num? ?? 0);
                            final num originalPrice = prod['price'] as num? ?? 0;

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: images.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: images[0],
                                        width: 54,
                                        height: 54,
                                        fit: BoxFit.cover,
                                      )
                                    : Container(width: 54, height: 54, color: Colors.grey[100]),
                              ),
                              title: Text(
                                prod['name'] ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              subtitle: Row(
                                children: [
                                  Text(
                                    'LKR ${price.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                      color: Colors.black,
                                    ),
                                  ),
                                  if (hasDiscount) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      'LKR ${originalPrice.toStringAsFixed(0)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey[400],
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => ProductDetailScreen(product: prod),
                                  ),
                                );
                              },
                            );
                          }),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.black,
                                side: const BorderSide(color: Colors.black),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _submitSearch,
                              child: Text(
                                'VIEW ALL RESULTS FOR "${_query.trim().toUpperCase()}"',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
    );
  }
}
