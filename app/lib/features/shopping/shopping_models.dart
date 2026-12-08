String euro(int cents) => '${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')} €';

class Merchant {
  final String id, name, category;
  final bool isDemo;
  const Merchant(this.id, this.name, this.category, this.isDemo);
  factory Merchant.fromMap(Map<String, dynamic> m) =>
      Merchant(m['id'], m['name'], m['category'], m['is_demo'] == true);
}

class Product {
  final String id, merchantId, name;
  final String? description;
  final int priceCents;
  const Product(this.id, this.merchantId, this.name, this.description, this.priceCents);
  factory Product.fromMap(Map<String, dynamic> m) => Product(
      m['id'], m['merchant_id'], m['name'], m['description'], m['price_cents'] as int);
}

class OrderItemView {
  final String productId, name;
  final int quantity, unitPriceCents;
  const OrderItemView(this.productId, this.name, this.quantity, this.unitPriceCents);
}

class OrderView {
  final String id, merchantId, merchantName, status;
  final DateTime createdAt;
  final int totalCents;
  final List<OrderItemView> items;
  const OrderView(this.id, this.merchantId, this.merchantName, this.status,
      this.createdAt, this.totalCents, this.items);

  factory OrderView.fromMap(Map<String, dynamic> m) => OrderView(
        m['id'], m['merchant_id'],
        (m['merchants']?['name'] ?? '') as String,
        m['status'],
        DateTime.parse(m['created_at']).toLocal(),
        m['total_cents'] as int,
        [
          for (final i in (m['order_items'] as List))
            OrderItemView(i['product_id'], (i['products']?['name'] ?? 'Produit') as String,
                i['quantity'] as int, i['unit_price_cents'] as int)
        ],
      );

  String get statusLabel => switch (status) {
        'placed' => 'Commande envoyée',
        'confirmed' => 'Confirmée par le commerçant',
        'preparing' => 'En préparation',
        'out_for_delivery' => 'En cours de livraison',
        'delivered' => 'Livrée',
        'cancelled' => 'Annulée',
        _ => 'Brouillon',
      };
  bool get inProgress => !{'delivered', 'cancelled', 'draft'}.contains(status);
}
