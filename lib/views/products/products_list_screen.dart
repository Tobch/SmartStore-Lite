import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../viewmodels/product_viewmodel.dart';
import '../../core/services/tts_stt_service.dart';
import '../../data/models/product_model.dart';
import 'product_detail_screen.dart';

class ProductsListScreen extends StatefulWidget {
  final bool isEmbedded;
  const ProductsListScreen({super.key, this.isEmbedded = false});

  @override
  State<ProductsListScreen> createState() => _ProductsListScreenState();
}

class _ProductsListScreenState extends State<ProductsListScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = context.read<ProductViewModel>().searchQuery;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProductViewModel>().loadProducts();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openProduct(ProductViewModel vm, ProductModel product) {
    vm.selectProduct(product);
    if (!widget.isEmbedded) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ProductDetailScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProductViewModel>();

    return Scaffold(
      appBar: widget.isEmbedded
          ? null
          : AppBar(title: const Text('Products Catalog')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search by name, brand, barcode, or category',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.mic),
                  tooltip: 'Voice search',
                  onPressed: () {
                    context.read<TtsSttService>().startListening((text) {
                      _searchController.text = text;
                      _handleSearch(text, vm);
                    });
                  },
                ),
              ),
              onChanged: (val) {
                if (!val.toLowerCase().startsWith('how many')) {
                  vm.searchProducts(val);
                }
              },
              onSubmitted: (val) => _handleSearch(val, vm),
            ),
          ),
          _FilterBar(vm: vm),
          Expanded(child: _buildResults(context, vm)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'products_fab',
        tooltip: 'Add product',
        child: const Icon(Icons.add),
        onPressed: () => Navigator.pushNamed(context, '/add_product'),
      ),
    );
  }

  Widget _buildResults(BuildContext context, ProductViewModel vm) {
    if (vm.isLoading && vm.filteredProducts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (vm.filteredProducts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            vm.onlyLowStock
                ? 'No low-stock products found! All items meet threshold.'
                : 'No products match. Change the filters or tap + to add one.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final products = vm.filteredProducts;
    final list = vm.isGridView
        ? GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: products.length,
            itemBuilder: (context, i) => _ProductGridCard(
              product: products[i],
              stock: vm.getProductStock(products[i].id),
              selected: widget.isEmbedded && vm.selectedProduct?.id == products[i].id,
              onTap: () => _openProduct(vm, products[i]),
            ),
          )
        : ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: products.length,
            itemBuilder: (context, i) => _ProductListTile(
              product: products[i],
              stock: vm.getProductStock(products[i].id),
              selected: widget.isEmbedded && vm.selectedProduct?.id == products[i].id,
              onTap: () => _openProduct(vm, products[i]),
            ),
          );

    return RefreshIndicator(
      onRefresh: () => context.read<ProductViewModel>().loadProducts(),
      child: list,
    );
  }

  /// Handles typed or spoken queries. "how many <product> in the <location>"
  /// reads the quantity at that location; "find <product>" and anything
  /// else filters the list.
  Future<void> _handleSearch(String query, ProductViewModel vm) async {
    final tts = context.read<TtsSttService>();
    final lowerQuery = query.toLowerCase().trim();

    if (!lowerQuery.startsWith('how many')) {
      final search = lowerQuery.startsWith('find ')
          ? lowerQuery.substring(5)
          : lowerQuery;
      _searchController.text = search;
      vm.searchProducts(search);
      return;
    }

    vm.searchProducts('');
    final location = vm.findLocationInPhrase(lowerQuery);
    final productPhrase = lowerQuery
        .replaceFirst('how many', '')
        .replaceAll(RegExp(r'\b(are there|is there|do we have|in the|at the|in|at)\b.*$'), '')
        .trim();
    final product = vm.findProductByName(productPhrase);

    if (product == null) {
      await tts.speak('I could not find $productPhrase in the catalog.');
      return;
    }

    if (location != null) {
      final qty = await vm.stockAt(product.id, location.id);
      await tts.speak('There are $qty ${product.name} in ${location.name}.');
    } else {
      final qty = await vm.totalStock(product.id);
      await tts.speak('There are $qty ${product.name} across all locations.');
    }
  }
}

class _FilterBar extends StatelessWidget {
  final ProductViewModel vm;
  const _FilterBar({required this.vm});

  @override
  Widget build(BuildContext context) {
    final sortLabels = {
      ProductSort.name: 'Name',
      ProductSort.price: 'Price',
      ProductSort.stock: 'Stock',
    };

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          FilterChip(
            avatar: const Icon(Icons.warning_amber_rounded, size: 16),
            label: const Text('Low stock'),
            selected: vm.onlyLowStock,
            onSelected: vm.setLowStockFilter,
          ),
          const SizedBox(width: 8),
          _MenuChip<String>(
            icon: Icons.category_outlined,
            label: vm.categoryFilter ?? 'All categories',
            active: vm.categoryFilter != null,
            items: {'': 'All categories', for (final c in vm.categories) c: c},
            onSelected: (c) => vm.setCategoryFilter(c.isEmpty ? null : c),
          ),
          const SizedBox(width: 8),
          _MenuChip<String>(
            icon: Icons.place_outlined,
            label: vm.locations
                    .where((l) => l.id == vm.locationFilter)
                    .firstOrNull
                    ?.name ??
                'All locations',
            active: vm.locationFilter != null,
            items: {'': 'All locations', for (final l in vm.locations) l.id: l.name},
            onSelected: (id) => vm.setLocationFilter(id.isEmpty ? null : id),
          ),
          const SizedBox(width: 8),
          _MenuChip<ProductSort>(
            icon: vm.sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
            label: 'Sort: ${sortLabels[vm.sortBy]}',
            active: true,
            items: sortLabels,
            onSelected: vm.setSort,
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: vm.isGridView ? 'List view' : 'Grid view',
            icon: Icon(vm.isGridView ? Icons.view_list : Icons.grid_view),
            onPressed: vm.toggleViewMode,
          ),
        ],
      ),
    );
  }
}

class _MenuChip<T> extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Map<T, String> items;
  final ValueChanged<T> onSelected;

  const _MenuChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.items,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: label,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final entry in items.entries)
          PopupMenuItem<T>(value: entry.key, child: Text(entry.value)),
      ],
      child: Chip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        backgroundColor:
            active ? Theme.of(context).colorScheme.secondaryContainer : null,
      ),
    );
  }
}

class _StockLabel extends StatelessWidget {
  final ProductModel product;
  final int stock;
  const _StockLabel({required this.product, required this.stock});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLow = stock < product.minStockThreshold;
    return Text(
      isLow ? 'Stock: $stock (low, limit ${product.minStockThreshold})' : 'Stock: $stock units',
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: isLow ? scheme.error : scheme.primary,
          ),
    );
  }
}

class _ProductImage extends StatelessWidget {
  final ProductModel product;
  final double size;
  const _ProductImage({required this.product, required this.size});

  @override
  Widget build(BuildContext context) {
    final url = product.imageUrl;
    if (url == null || url.isEmpty) return Icon(Icons.inventory, size: size);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(Icons.inventory, size: size),
      ),
    );
  }
}

class _ProductListTile extends StatelessWidget {
  final ProductModel product;
  final int stock;
  final bool selected;
  final VoidCallback onTap;

  const _ProductListTile({
    required this.product,
    required this.stock,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      selected: selected,
      selectedTileColor: scheme.primaryContainer,
      selectedColor: scheme.onPrimaryContainer,
      leading: _ProductImage(product: product, size: 50),
      title: Text(product.name, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${product.category} • EGP ${product.price.toStringAsFixed(2)}'),
          const SizedBox(height: 2),
          _StockLabel(product: product, stock: stock),
        ],
      ),
      isThreeLine: true,
      onTap: onTap,
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  final ProductModel product;
  final int stock;
  final bool selected;
  final VoidCallback onTap;

  const _ProductGridCard({
    required this.product,
    required this.stock,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      color: selected ? theme.colorScheme.primaryContainer : null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(child: _ProductImage(product: product, size: 72)),
              ),
              const SizedBox(height: 8),
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              Text(
                'EGP ${product.price.toStringAsFixed(2)}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              _StockLabel(product: product, stock: stock),
            ],
          ),
        ),
      ),
    );
  }
}
