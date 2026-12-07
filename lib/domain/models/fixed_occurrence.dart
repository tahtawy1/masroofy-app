import 'dart:math' as math;

/// Status of a fixed expense occurrence within a budget cycle.
enum OccurrenceStatus {
  pending('pending'),
  paid('paid'),
  skipped('skipped');

  const OccurrenceStatus(this.dbValue);

  final String dbValue;

  static OccurrenceStatus fromDb(String value) {
    return OccurrenceStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'status',
        'Unknown OccurrenceStatus',
      ),
    );
  }
}

/// Immutable domain representation of a fixed expense obligation snapshot.
final class FixedOccurrence {
  const FixedOccurrence({
    required this.id,
    required this.cycleId,
    required this.templateId,
    required this.categoryId,
    required this.nameSnapshot,
    required this.expectedAmount,
    required this.dueDate,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int cycleId;
  final int templateId;
  final int categoryId;
  final String nameSnapshot;
  final int expectedAmount;
  final String? dueDate;
  final OccurrenceStatus status;
  final int createdAt;
  final int updatedAt;
}

/// Pairs a [FixedOccurrence] with its derived [paidAmount] sum from `fixed_payment` rows.
final class FixedOccurrenceWithPaid {
  const FixedOccurrenceWithPaid({
    required this.occurrence,
    required this.paidAmount,
  });

  final FixedOccurrence occurrence;
  final int paidAmount;

  int get remainingAmount =>
      math.max(occurrence.expectedAmount - paidAmount, 0);
}
