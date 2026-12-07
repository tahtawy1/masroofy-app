import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/app.dart';
import 'package:masroofy_app/core/router/app_router.dart';
import 'package:masroofy_app/features/dashboard/screens/dashboard_screen.dart';
import 'package:masroofy_app/features/fixed_expenses/screens/fixed_expenses_screen.dart';
import 'package:masroofy_app/features/transactions/screens/transactions_screen.dart';

void main() {
  testWidgets('App boots with 3 navigation tabs and switches cleanly', (
    WidgetTester tester,
  ) async {
    final router = createAppRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(MasroofyApp(router: router));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();
    expect(find.byType(TransactionsScreen), findsOneWidget);

    await tester.tap(find.text('Fixed'));
    await tester.pumpAndSettle();
    expect(find.byType(FixedExpensesScreen), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
  });
}
