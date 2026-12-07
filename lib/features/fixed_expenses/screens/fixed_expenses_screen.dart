import 'package:flutter/material.dart';

/// Minimal placeholder screen for the Fixed Expenses navigation tab.
class FixedExpensesScreen extends StatelessWidget {
  const FixedExpensesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fixed Expenses')),
      body: const Center(child: Text('Fixed Expenses')),
    );
  }
}
