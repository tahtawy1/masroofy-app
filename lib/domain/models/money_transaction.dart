/// Supported cash-affecting transaction types.
enum TransactionType {
  openingBalance('opening_balance'),
  income('income'),
  carriedBalance('carried_balance'),
  variableExpense('variable_expense'),
  fixedPayment('fixed_payment');

  const TransactionType(this.dbValue);

  final String dbValue;

  static TransactionType fromDb(String value) {
    return TransactionType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () =>
          throw ArgumentError.value(value, 'type', 'Unknown TransactionType'),
    );
  }
}

/// Immutable domain representation of a financial transaction.
final class MoneyTransaction {
  const MoneyTransaction({
    required this.id,
    required this.cycleId,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.occurrenceId,
    required this.date,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int cycleId;
  final TransactionType type;
  final int amount;
  final int? categoryId;
  final int? occurrenceId;
  final String date;
  final String? note;
  final int createdAt;
  final int updatedAt;
}
