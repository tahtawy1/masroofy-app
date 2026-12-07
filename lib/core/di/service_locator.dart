import 'package:get_it/get_it.dart';

import '../../data/category_repository.dart';
import '../../data/cycle_repository.dart';
import '../../data/fixed_expense_repository.dart';
import '../../data/transaction_repository.dart';
import '../../domain/time/clock.dart';
import '../database/app_database.dart';
import '../time/system_clock.dart';

/// Centralized GetIt composition root.
///
/// Widgets and Cubits must NEVER access [serviceLocator] directly;
/// dependencies are resolved here or at `BlocProvider` / route boundaries and
/// injected through constructors.
final GetIt serviceLocator = GetIt.instance;

/// Registers foundation and data-layer dependencies for the application.
///
/// Optional overrides ([clock], [database]) allow deterministic testing without
/// modifying production defaults.
Future<void> configureDependencies({
  Clock? clock,
  AppDatabase? database,
}) async {
  await serviceLocator.reset();

  serviceLocator.registerLazySingleton<Clock>(
    () => clock ?? const SystemClock(),
  );

  serviceLocator.registerLazySingleton<AppDatabase>(
    () => database ?? AppDatabase(),
    dispose: (db) => db.close(),
  );

  serviceLocator.registerLazySingleton<CategoryRepository>(
    () => CategoryRepository(
      serviceLocator<AppDatabase>(),
      serviceLocator<Clock>(),
    ),
  );

  serviceLocator.registerLazySingleton<CycleRepository>(
    () =>
        CycleRepository(serviceLocator<AppDatabase>(), serviceLocator<Clock>()),
  );

  serviceLocator.registerLazySingleton<TransactionRepository>(
    () => TransactionRepository(
      serviceLocator<AppDatabase>(),
      serviceLocator<CycleRepository>(),
      serviceLocator<Clock>(),
    ),
  );

  serviceLocator.registerLazySingleton<FixedExpenseRepository>(
    () => FixedExpenseRepository(
      serviceLocator<AppDatabase>(),
      serviceLocator<CycleRepository>(),
      serviceLocator<Clock>(),
    ),
  );
}
