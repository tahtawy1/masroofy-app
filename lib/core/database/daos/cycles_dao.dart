import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/cycles_table.dart';

part 'cycles_dao.g.dart';

/// Persistence operations for `cycles`.
@DriftAccessor(tables: [Cycles])
class CyclesDao extends DatabaseAccessor<AppDatabase> with _$CyclesDaoMixin {
  CyclesDao(super.db);

  Stream<Cycle?> watchActiveCycle() {
    return (select(
      cycles,
    )..where((t) => t.status.equals('active'))).watchSingleOrNull();
  }

  Future<Cycle?> getActiveCycle() {
    return (select(
      cycles,
    )..where((t) => t.status.equals('active'))).getSingleOrNull();
  }

  Future<Cycle?> getLatestClosedCycle() {
    return (select(cycles)
          ..where((t) => t.status.equals('closed'))
          ..orderBy([(t) => OrderingTerm.desc(t.endDate)])
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<List<Cycle>> watchClosedCycles() {
    return (select(cycles)
          ..where((t) => t.status.equals('closed'))
          ..orderBy([(t) => OrderingTerm.desc(t.startDate)]))
        .watch();
  }

  Future<Cycle?> getCycleById(int id) {
    return (select(cycles)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<bool> hasAnyCycle() async {
    final row = await (select(cycles)..limit(1)).getSingleOrNull();
    return row != null;
  }

  Future<int> insertCycle(CyclesCompanion entry) {
    return into(cycles).insert(entry);
  }

  Future<int> closeCycle({
    required int cycleId,
    required int closedAtUtcMs,
    required int updatedAtUtcMs,
  }) {
    return (update(cycles)..where(
          (t) =>
              t.id.equals(cycleId) &
              t.status.equals('active') &
              t.closedAt.isNull(),
        ))
        .write(
          CyclesCompanion(
            status: const Value('closed'),
            closedAt: Value(closedAtUtcMs),
            updatedAt: Value(updatedAtUtcMs),
          ),
        );
  }

  Future<int> markDatesLocked({
    required int cycleId,
    required int updatedAtUtcMs,
  }) {
    return (update(
      cycles,
    )..where((t) => t.id.equals(cycleId) & t.datesLocked.equals(false))).write(
      CyclesCompanion(
        datesLocked: const Value(true),
        updatedAt: Value(updatedAtUtcMs),
      ),
    );
  }

  Future<int> updateCycleDates({
    required int cycleId,
    required String startDate,
    required String endDate,
    required int updatedAtUtcMs,
  }) {
    return (update(cycles)..where(
          (t) =>
              t.id.equals(cycleId) &
              t.status.equals('active') &
              t.datesLocked.equals(false),
        ))
        .write(
          CyclesCompanion(
            startDate: Value(startDate),
            endDate: Value(endDate),
            updatedAt: Value(updatedAtUtcMs),
          ),
        );
  }
}
