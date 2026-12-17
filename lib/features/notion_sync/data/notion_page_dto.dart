/// Notion Page HTTP API 回應資料傳輸物件 (DTO)
class NotionPageDto {
  final String id;
  final DateTime? lastEditedTime;
  final Map<String, dynamic> properties;

  NotionPageDto({
    required this.id,
    this.lastEditedTime,
    required this.properties,
  });

  factory NotionPageDto.fromJson(Map<String, dynamic> json) {
    final rawEdited = json['last_edited_time'] as String?;
    return NotionPageDto(
      id: json['id'] as String,
      lastEditedTime: rawEdited != null ? DateTime.tryParse(rawEdited) : null,
      properties: json['properties'] as Map<String, dynamic>? ?? {},
    );
  }
}
