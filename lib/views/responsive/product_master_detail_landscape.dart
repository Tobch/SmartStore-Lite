import 'package:flutter/material.dart';
import '../products/products_list_screen.dart';
import '../products/product_detail_screen.dart';

/// Phone portrait: list only. Tablets and any landscape screen: the list
/// and the selected product's details side by side.
class ProductResponsiveWrapper extends StatelessWidget {
  const ProductResponsiveWrapper({super.key});

  static bool useSplitLayout(Size size) =>
      size.width >= 840 || (size.width > size.height && size.width >= 600);

  @override
  Widget build(BuildContext context) {
    if (!useSplitLayout(MediaQuery.sizeOf(context))) {
      return const ProductsListScreen(isEmbedded: false);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Products Catalog')),
      body: const SafeArea(
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: ProductsListScreen(isEmbedded: true),
            ),
            VerticalDivider(width: 1, thickness: 1),
            Expanded(
              flex: 3,
              child: ProductDetailScreen(isEmbedded: true),
            ),
          ],
        ),
      ),
    );
  }
}
