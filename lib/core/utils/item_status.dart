/// Progress of a memory, event or reminder.
enum ItemStatus {
  notStarted('not_started', 'Not started'),
  inProgress('in_progress', 'In progress'),
  completed('completed', 'Completed');

  const ItemStatus(this.apiValue, this.label);

  /// Value the backend sends and expects.
  final String apiValue;
  final String label;

  static ItemStatus parse(String? raw) =>
      ItemStatus.values.firstWhere((s) => s.apiValue == raw, orElse: () => ItemStatus.notStarted);
}
