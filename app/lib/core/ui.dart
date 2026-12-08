import 'package:flutter/material.dart';

void toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
    .showSnackBar(SnackBar(content: Text(m, style: const TextStyle(fontSize: 18))));

Future<bool> confirmDialog(BuildContext c, String title) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Non', style: TextStyle(fontSize: 19))),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Oui', style: TextStyle(fontSize: 19))),
        ],
      ),
    ) ?? false;
