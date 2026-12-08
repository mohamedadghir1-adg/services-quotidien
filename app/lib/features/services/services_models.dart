import 'package:flutter/material.dart';

class ServiceCategory {
  final String key, label;
  final IconData icon;
  final Color color;
  const ServiceCategory(this.key, this.label, this.icon, this.color);
}

const serviceCategories = [
  ServiceCategory('menage', 'Ménage', Icons.cleaning_services, Color(0xFF00838F)),
  ServiceCategory('jardinage', 'Jardinage', Icons.yard, Color(0xFF2E7D32)),
  ServiceCategory('bricolage', 'Bricolage', Icons.handyman, Color(0xFFEF6C00)),
  ServiceCategory('plomberie', 'Plomberie', Icons.plumbing, Color(0xFF1565C0)),
  ServiceCategory('electricite', 'Électricité', Icons.electrical_services, Color(0xFFF9A825)),
  ServiceCategory('aide_domicile', 'Aide à domicile', Icons.volunteer_activism, Color(0xFFAD1457)),
  ServiceCategory('transport', 'Transport', Icons.directions_car, Color(0xFF4E342E)),
  ServiceCategory('accompagnement_medical', 'Accompagnement médical', Icons.medical_services, Color(0xFFC62828)),
  ServiceCategory('assistance_administrative', 'Assistance administrative', Icons.description, Color(0xFF6A1B9A)),
];

ServiceCategory categoryOf(String key) =>
    serviceCategories.firstWhere((c) => c.key == key, orElse: () => serviceCategories.first);

class ServicePro {
  final String id, name, category;
  final String? description;
  final int? hourlyRateCents;
  final double? rating;
  final bool isDemo;
  ServicePro(Map<String, dynamic> m)
      : id = m['id'], name = m['name'], category = m['category'],
        description = m['description'],
        hourlyRateCents = m['hourly_rate_cents'] as int?,
        rating = (m['rating'] as num?)?.toDouble(),
        isDemo = m['is_demo'] == true;
}

const bookingStatusLabels = {
  'requested': 'Demande envoyée',
  'confirmed': 'Confirmée',
  'done': 'Terminée',
  'cancelled': 'Annulée',
};

class Booking {
  final String id, providerName, category, status;
  final DateTime scheduledAt;
  final String? notes;
  Booking(Map<String, dynamic> m)
      : id = m['id'], status = m['status'],
        providerName = (m['providers']?['name'] ?? 'Prestataire') as String,
        category = (m['providers']?['category'] ?? 'menage') as String,
        scheduledAt = DateTime.parse(m['scheduled_at']).toLocal(),
        notes = m['notes'];
  bool get cancellable => (status == 'requested' || status == 'confirmed') && scheduledAt.isAfter(DateTime.now());
}
