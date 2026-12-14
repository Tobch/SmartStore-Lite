import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../viewmodels/product_viewmodel.dart';
import '../../viewmodels/stock_movement_viewmodel.dart';
import '../movements/movement_history_screen.dart';
import 'product_edit_screen.dart';

class ProductDetailScreen extends StatelessWidget {
  final bool isEmbedded;
  const ProductDetailScreen({super.key, this.isEmbedded = false});

  Future<void> _openHistory(BuildContext context, String productId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MovementHistoryScreen(productId: productId),
      ),
    );
    if (context.mounted) {
      context.read<StockMovementViewModel>().loadMovements();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProductViewModel>();
    final product = vm.selectedProduct;
    final locations = vm.locations;
    final stockByLocation = vm.selectedStockByLocation;

    if (product == null) {
      return Scaffold(
        appBar: isEmbedded ? null : AppBar(title: const Text('Details')),
        body: const Center(child: Text('Select a product to view details.')),
      );
    }

    final actions = [
      IconButton(
        icon: const Icon(Icons.history),
        tooltip: 'Movement history',
        onPressed: () => _openHistory(context, product.id),
      ),
      IconButton(
        icon: const Icon(Icons.edit),
        tooltip: 'Edit product',
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProductEditScreen(product: product),
            ),
          );
        },
      ),
    ];

    return Scaffold(
      appBar: isEmbedded
          ? null
          : AppBar(title: Text(product.name), actions: actions),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (product.imageUrl != null && product.imageUrl!.isNotEmpty)
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    product.imageUrl!,
                    height: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.inventory, size: 100),
                  ),
                ),
              )
            else
              const Center(child: Icon(Icons.image_not_supported, size: 100)),
            
            if (isEmbedded)
              Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
            const SizedBox(height: 24),
            Text(product.name, style: Theme.of(context).textTheme.headlineMedium),
            Text(product.brand ?? 'No Brand', style: Theme.of(context).textTheme.titleMedium),
            const Divider(height: 32),
            
            _buildDetailRow(context, 'Barcode', product.barcode),
            _buildDetailRow(context, 'Category', product.category),
            _buildDetailRow(context, 'Unit Price', 'EGP ${product.price.toStringAsFixed(2)}'),
            _buildDetailRow(context, 'Low Stock Alert At', '${product.minStockThreshold} units'),
            
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.history),
              label: const Text('View movement history'),
              onPressed: () => _openHistory(context, product.id),
            ),
            const SizedBox(height: 24),
            Text('Stock by Location:', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),

            if (vm.isLoadingSelectedStock && stockByLocation.isEmpty)
              const Center(child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(),
              ))
            else if (locations.isEmpty)
              const Text('No locations found.')
            else
              ...locations.map((loc) {
                final qty = stockByLocation[loc.id] ?? 0;
                final isLow = qty < product.minStockThreshold;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8.0),
                  child: ListTile(
                    leading: Icon(
                      loc.isWarehouse ? Icons.warehouse : Icons.store,
                      color: isLow ? Colors.red : Colors.blue,
                    ),
                    title: Text(loc.name),
                    subtitle: Text(loc.code),
                    trailing: Text(
                      '$qty Units',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isLow ? Colors.red : null,
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(value, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}
