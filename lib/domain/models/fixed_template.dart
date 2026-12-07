/// Immutable domain representation of a recurring fixed expense template.
final class FixedTemplate {
  const FixedTemplate({
    required this.id,
    required this.name,
    required this.defaultAmount,
    required this.categoryId,
    required this.dueDay,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final int defaultAmount;
  final int categoryId;
  final int? dueDay;
  final bool isActive;
  final int createdAt;
  final int updatedAt;
}
