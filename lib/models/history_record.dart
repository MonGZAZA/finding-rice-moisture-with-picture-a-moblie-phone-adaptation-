import 'package:hive/hive.dart';

part 'history_record.g.dart';   // ไฟล์ .g.dart จะถูกสร้างโดย build_runner :contentReference[oaicite:6]{index=6}

@HiveType(typeId: 0)            // typeId ต้องไม่ซ้ำกับคลาสอื่น :contentReference[oaicite:7]{index=7}
class HistoryRecord {
  @HiveField(0)
  final String imagePath;

  @HiveField(1)
  final double moisture;

  @HiveField(2)
  final DateTime timestamp;

  HistoryRecord({
    required this.imagePath,
    required this.moisture,
    required this.timestamp,
  });
}
