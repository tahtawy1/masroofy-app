/// Distinguishes income sources from expense categories.
enum CategoryKind {
  incomeSource('income_source'),
  expense('expense');

  const CategoryKind(this.dbValue);

  final String dbValue;

  static CategoryKind fromDb(String value) {
    return CategoryKind.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () =>
          throw ArgumentError.value(value, 'kind', 'Unknown CategoryKind'),
    );
  }
}

/// Immutable domain representation of an income source or expense category.
final class Category {
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    required this.isDefault,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final CategoryKind kind;
  final bool isDefault;
  final bool isArchived;
  final int createdAt;
  final int updatedAt;
}
