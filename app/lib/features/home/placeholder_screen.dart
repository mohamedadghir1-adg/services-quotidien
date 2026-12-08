import 'package:flutter/material.dart';

/// Écran provisoire pour les modules non encore développés.
class PlaceholderScreen extends StatelessWidget {
  final String title;
  const PlaceholderScreen({super.key, required this.title});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Module en cours de développement.\n(Version de démonstration)',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 22)),
          ),
        ),
      );
}
