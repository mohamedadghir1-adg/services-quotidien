import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HealthHubScreen extends StatelessWidget {
  const HealthHubScreen({super.key});

  Widget _big(BuildContext c, IconData i, String t, Color col, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: SizedBox(
          height: 96,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: col, disabledBackgroundColor: Colors.grey.shade400),
            icon: Icon(i, size: 40),
            label: Text(t, style: const TextStyle(fontSize: 24)),
            onPressed: onTap,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ma santé')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          _big(context, Icons.medication, 'Mes médicaments', const Color(0xFFC62828),
              () => context.push('/medicaments')),
          _big(context, Icons.shield, 'Ma mutuelle', const Color(0xFF00838F),
              () => context.push('/mutuelle')),
          _big(context, Icons.euro, 'Remboursements (bientôt)', const Color(0xFF6A1B9A), null),
        ]),
      );
}
