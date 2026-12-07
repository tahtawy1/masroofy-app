/// Lifecycle state of a budget cycle.
enum CycleStatus {
  active('active'),
  closed('closed');

  const CycleStatus(this.dbValue);

  final String dbValue;

  static CycleStatus fromDb(String value) {
    return CycleStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () =>
          throw ArgumentError.value(value, 'status', 'Unknown CycleStatus'),
    );
  }
}

/// Immutable domain representation of a budget cycle.
final class BudgetCycle {
  const BudgetCycle({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.datesLocked,
    required this.closedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String startDate;
  final String endDate;
  final CycleStatus status;
  final bool datesLocked;
  final int? closedAt;
  final int createdAt;
  final int updatedAt;

  bool get isActive => status == CycleStatus.active;
  bool get isClosed => status == CycleStatus.closed;
}
