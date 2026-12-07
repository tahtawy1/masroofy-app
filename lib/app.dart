import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

/// Root application widget for Masroofy.
class MasroofyApp extends StatefulWidget {
  const MasroofyApp({this.router, super.key});

  final GoRouter? router;

  @override
  State<MasroofyApp> createState() => _MasroofyAppState();
}

class _MasroofyAppState extends State<MasroofyApp> {
  late final GoRouter _router = widget.router ?? createAppRouter();

  @override
  void dispose() {
    if (widget.router == null) {
      _router.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Masroofy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: _router,
    );
  }
}
