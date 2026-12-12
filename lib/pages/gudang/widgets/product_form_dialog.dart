import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../product_form_page.dart';

/// Kompatibilitas wrapper: meneruskan panggilan form produk ke halaman penuh [ProductFormPage].
class ProductFormDialog {
  static Future<void> show(
    BuildContext context, {
    Product? product,
    VoidCallback? onProductSaved,
  }) {
    return ProductFormPage.open(
      context,
      product: product,
      onProductSaved: onProductSaved,
    );
  }
}
