import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofy_app/core/database/app_database.dart';
import 'package:masroofy_app/core/di/service_locator.dart';
import 'package:masroofy_app/core/time/system_clock.dart';
import 'package:masroofy_app/data/category_repository.dart';
import 'package:masroofy_app/data/cycle_repository.dart';
import 'package:masroofy_app/data/fixed_expense_repository.dart';
import 'package:masroofy_app/data/transaction_repository.dart';
import 'package:masroofy_app/domain/time/clock.dart';

final class _FakeClock implements Clock {
  const _FakeClock();

  @override
  String localToday() => '2026-12-07';

  @override
  int nowUtcMs() => 1796601600000;
}

void main() {
  tearDown(() async {
    await serviceLocator.reset();
  });

  test(
    'configureDependencies registers SystemClock and all repositories and allows overrides',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final db1 = AppDatabase.forTesting(NativeDatabase.memory());
      await configureDependencies(database: db1);
      expect(serviceLocator<Clock>(), isA<SystemClock>());
      expect(serviceLocator<AppDatabase>(), same(db1));
      expect(serviceLocator<CategoryRepository>(), isA<CategoryRepository>());
      expect(serviceLocator<CycleRepository>(), isA<CycleRepository>());
      expect(
        serviceLocator<TransactionRepository>(),
        isA<TransactionRepository>(),
      );
      expect(
        serviceLocator<FixedExpenseRepository>(),
        isA<FixedExpenseRepository>(),
      );

      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      await configureDependencies(clock: const _FakeClock(), database: db2);
      expect(serviceLocator<Clock>().localToday(), '2026-12-07');
      expect(serviceLocator<AppDatabase>(), same(db2));
    },
  );
}
