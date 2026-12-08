import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Titulaire dont le proche gère le compte (null = mon propre compte).
class ActingFor {
  final String id;
  final String name;
  const ActingFor(this.id, this.name);
}

final actingOwnerProvider = StateProvider<ActingFor?>((ref) => null);
