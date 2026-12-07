import 'package:flutter/material.dart';

/// Minimal placeholder screen for the Home (Dashboard) navigation tab.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Masroofy')),
      body: const Center(child: Text('Dashboard')),
    );
  }
}
