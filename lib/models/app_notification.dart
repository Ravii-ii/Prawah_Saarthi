class AppNotification {
  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.title,
    required this.message,
    required this.type,
    required this.relatedItemType,
    required this.relatedItemId,
    required this.createdAt,
    required this.isRead,
  });

  final String id;
  final String recipientId;
  final String title;
  final String message;
  final String type;
  final String relatedItemType;
  final String relatedItemId;
  final DateTime createdAt;
  final bool isRead;

  factory AppNotification.fromJson(Map<String, dynamic> row) {
    String requiredString(String key) {
      final value = row[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Notification is missing $key.');
      }
      return value.trim();
    }

    final createdAtValue = row['created_at'];
    if (createdAtValue is! String) {
      throw const FormatException('Notification has an invalid created_at.');
    }
    final isReadValue = row['is_read'];
    if (isReadValue is! bool) {
      throw const FormatException('Notification has an invalid is_read value.');
    }

    return AppNotification(
      id: requiredString('id'),
      recipientId: requiredString('recipient_id'),
      title: requiredString('title'),
      message: requiredString('message'),
      type: requiredString('type'),
      relatedItemType: requiredString('related_item_type'),
      relatedItemId: requiredString('related_item_id'),
      createdAt: DateTime.parse(createdAtValue).toLocal(),
      isRead: isReadValue,
    );
  }
}
