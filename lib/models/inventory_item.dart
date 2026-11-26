class InventoryItem {
  InventoryItem({
    required this.code,
    required this.format,
    required this.name,
    required this.quantity,
    required this.zone,
    required this.lastScannedAt,
    this.latitude,
    this.longitude,
  });

  final String code;
  final String format;
  String name;
  int quantity;
  String zone;
  DateTime lastScannedAt;
  double? latitude;
  double? longitude;

  Map<String, dynamic> toJson() => {
        'code': code,
        'format': format,
        'name': name,
        'quantity': quantity,
        'zone': zone,
        'lastScannedAt': lastScannedAt.toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
      };

  factory InventoryItem.fromJson(Map<String, dynamic> json) => InventoryItem(
        code: json['code'] as String,
        format: (json['format'] as String?) ?? 'unknown',
        name: (json['name'] as String?) ?? 'Product ${json['code']}',
        quantity: (json['quantity'] as int?) ?? 1,
        zone: (json['zone'] as String?) ?? 'Unassigned',
        lastScannedAt: DateTime.tryParse(json['lastScannedAt'] as String? ?? '') ??
            DateTime.now(),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
      );
}

class FallIncident {
  FallIncident({
    required this.timestamp,
    required this.peakGyro,
    required this.zone,
    required this.status,
    this.peakDecibels,
    this.triggerReason = 'Fall detected',
    this.latitude,
    this.longitude,
  });

  final DateTime timestamp;
  final double peakGyro;
  final double? peakDecibels;
  final String triggerReason;
  final String zone;
  final String status;
  final double? latitude;
  final double? longitude;
}

class WarehousePoint {
  const WarehousePoint({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
  });

  final double latitude;
  final double longitude;
  final DateTime timestamp;
}
