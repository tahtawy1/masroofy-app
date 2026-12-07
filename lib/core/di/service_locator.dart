import 'package:get_it/get_it.dart';

import '../../domain/time/clock.dart';
import '../time/system_clock.dart';

/// Centralized GetIt composition root.
///
/// Widgets and Cubits must NEVER access [serviceLocator] directly;
/// dependencies are resolved here or at `BlocProvider` / route boundaries and
/// injected through constructors.
final GetIt serviceLocator = GetIt.instance;

/// Registers foundation dependencies for the application.
///
/// Optional overrides (such as [clock]) allow deterministic testing without
/// modifying production defaults.
Future<void> configureDependencies({Clock? clock}) async {
  if (serviceLocator.isRegistered<Clock>()) {
    await serviceLocator.unregister<Clock>();
  }
  serviceLocator.registerLazySingleton<Clock>(
    () => clock ?? const SystemClock(),
  );
}
