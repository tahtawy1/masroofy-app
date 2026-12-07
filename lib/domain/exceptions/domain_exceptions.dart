/// Base class for all typed domain and repository exceptions.
///
/// Kept completely independent of Flutter so domain and data layers can throw
/// structured errors without UI coupling.
sealed class MasroofyException implements Exception {
  const MasroofyException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when attempting to mutate a closed budget cycle or its records.
final class ClosedCycleException extends MasroofyException {
  const ClosedCycleException([
    super.message = 'Closed budget cycles are read-only.',
  ]);
}

/// Thrown when a financial mutation is attempted while no active cycle exists.
final class NoActiveCycleException extends MasroofyException {
  const NoActiveCycleException([
    super.message = 'No active budget cycle exists.',
  ]);
}

/// Thrown when attempting to edit first-cycle dates after a transaction has locked them.
final class LockedCycleDatesException extends MasroofyException {
  const LockedCycleDatesException([
    super.message = 'First-cycle dates are permanently locked.',
  ]);
}

/// Thrown when creating or renaming a category/source with an existing name.
final class DuplicateCategoryException extends MasroofyException {
  const DuplicateCategoryException([
    super.message = 'A category with this name already exists.',
  ]);
}

/// Thrown when attempting to hard-delete an entity referenced by existing records.
final class ReferencedEntityException extends MasroofyException {
  const ReferencedEntityException([
    super.message = 'This item cannot be deleted because it is in use.',
  ]);
}

/// Thrown when a transaction violates domain validation rules (amount or date bounds).
final class InvalidTransactionException extends MasroofyException {
  const InvalidTransactionException([
    super.message = 'The transaction details are invalid.',
  ]);
}

/// Thrown when monetary input cannot be parsed into valid integer piastres.
final class InvalidMoneyInputException extends MasroofyException {
  const InvalidMoneyInputException([
    super.message = 'Enter a valid amount with up to two decimal places.',
  ]);
}
