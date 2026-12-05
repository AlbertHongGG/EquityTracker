class SimulatedNotification {
  final String packageName;
  final String title;
  final String body;
  final DateTime timestamp;

  const SimulatedNotification({
    required this.packageName,
    required this.title,
    required this.body,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() {
    return {
      'packageName': packageName,
      'title': title,
      'body': body,
      'timestamp': timestamp.millisecondsSinceEpoch,
    };
  }
}
