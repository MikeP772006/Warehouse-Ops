import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/inventory_item.dart';
import '../services/warehouse_state.dart';

class LocationPanel extends StatelessWidget {
  const LocationPanel({super.key, required this.state});

  final WarehouseState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (dx, dy) = state.relativeWarehouseMeters;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // --- GPS Status Header Card ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      state.gpsTracking ? Icons.gps_fixed : Icons.gps_not_fixed,
                      color: state.gpsTracking
                          ? Colors.green
                          : theme.colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Warehouse GPS Tracker',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            state.gpsStatus,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: state.gpsTracking
                          ? state.stopGpsTracking
                          : state.startGpsTracking,
                      child: Text(state.gpsTracking ? 'Pause' : 'Start GPS'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warehouse_outlined,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Current Zone: ${state.currentWarehouseZone}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Interactive 2D Warehouse Floor Map ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Warehouse Floor Map (40m × 40m)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'X: ${dx.toStringAsFixed(1)}m, Y: ${dy.toStringAsFixed(1)}m',
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AspectRatio(
                  aspectRatio: 1.25,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CustomPaint(
                      painter: _WarehouseMapPainter(
                        originLat: state.originLat,
                        originLng: state.originLng,
                        currentLat: state.latitude,
                        currentLng: state.longitude,
                        history: state.locationHistory,
                        primaryColor: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: state.latitude != null
                          ? state.calibrateWarehouseOrigin
                          : null,
                      icon: const Icon(Icons.my_location),
                      label: const Text('Set Center Here'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: state.simulateWarehouseWalk,
                      icon: const Icon(Icons.directions_walk),
                      label: const Text('Simulate Walk (Demo)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Raw GPS Coordinates Grid ---
        Row(
          children: [
            Expanded(
              child: _TelemetryTile(
                label: 'Latitude',
                value: state.latitude?.toStringAsFixed(6) ?? '--',
                icon: Icons.north,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TelemetryTile(
                label: 'Longitude',
                value: state.longitude?.toStringAsFixed(6) ?? '--',
                icon: Icons.east,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _TelemetryTile(
                label: 'GPS Accuracy',
                value: state.accuracy != null
                    ? '±${state.accuracy!.toStringAsFixed(1)} m'
                    : '--',
                icon: Icons.radar,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TelemetryTile(
                label: 'Worker Speed',
                value: state.speed != null
                    ? '${state.speed!.toStringAsFixed(2)} m/s'
                    : '--',
                icon: Icons.speed,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TelemetryTile extends StatelessWidget {
  const _TelemetryTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WarehouseMapPainter extends CustomPainter {
  _WarehouseMapPainter({
    required this.originLat,
    required this.originLng,
    required this.currentLat,
    required this.currentLng,
    required this.history,
    required this.primaryColor,
  });

  final double? originLat;
  final double? originLng;
  final double? currentLat;
  final double? currentLng;
  final List<WarehousePoint> history;
  final Color primaryColor;

  Offset _toCanvas(double lat, double lng, Size size) {
    if (originLat == null || originLng == null) {
      return Offset(size.width / 2, size.height / 2);
    }
    const halfSpanMeters = 20.0;
    const metersPerDegLat = 111320.0;
    final metersPerDegLng =
        111320.0 * math.cos(originLat! * math.pi / 180.0);

    final dx = (lng - originLng!) * metersPerDegLng;
    final dy = (lat - originLat!) * metersPerDegLat;

    final nx = ((dx / halfSpanMeters) * 0.5 + 0.5).clamp(0.05, 0.95);
    final ny = (0.5 - (dy / halfSpanMeters) * 0.5).clamp(0.05, 0.95);

    return Offset(nx * size.width, ny * size.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final halfW = size.width / 2;
    final halfH = size.height / 2;

    // 4 Warehouse Zones
    final zones = [
      (Rect.fromLTWH(0, 0, halfW, halfH), const Color(0xFFE3F2FD), 'Zone A\nReceiving'),
      (Rect.fromLTWH(halfW, 0, halfW, halfH), const Color(0xFFE8F5E9), 'Zone B\nStorage Racks'),
      (Rect.fromLTWH(0, halfH, halfW, halfH), const Color(0xFFFFF8E1), 'Zone C\nPacking'),
      (Rect.fromLTWH(halfW, halfH, halfW, halfH), const Color(0xFFF3E5F5), 'Zone D\nDispatch'),
    ];

    for (final (rect, color, label) in zones) {
      canvas.drawRect(rect, Paint()..color = color);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.black54,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(rect.left + 10, rect.top + 10));
    }

    // Grid lines
    final gridPaint = Paint()
      ..color = Colors.black12
      ..strokeWidth = 1;
    for (int i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      final y = size.height * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Zone dividers
    final dividerPaint = Paint()
      ..color = Colors.black26
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(halfW, 0), Offset(halfW, size.height), dividerPaint);
    canvas.drawLine(Offset(0, halfH), Offset(size.width, halfH), dividerPaint);

    // Breadcrumb trail
    if (history.length > 1) {
      final trailPath = Path();
      final first = _toCanvas(history.first.latitude, history.first.longitude, size);
      trailPath.moveTo(first.dx, first.dy);
      for (final point in history.skip(1)) {
        final offset = _toCanvas(point.latitude, point.longitude, size);
        trailPath.lineTo(offset.dx, offset.dy);
      }
      canvas.drawPath(
        trailPath,
        Paint()
          ..color = primaryColor.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    // Current worker marker
    if (currentLat != null && currentLng != null) {
      final pos = _toCanvas(currentLat!, currentLng!, size);
      canvas.drawCircle(
        pos,
        16,
        Paint()..color = primaryColor.withValues(alpha: 0.2),
      );
      canvas.drawCircle(pos, 8, Paint()..color = Colors.white);
      canvas.drawCircle(pos, 6, Paint()..color = primaryColor);
    }
  }

  @override
  bool shouldRepaint(covariant _WarehouseMapPainter oldDelegate) =>
      oldDelegate.currentLat != currentLat ||
      oldDelegate.currentLng != currentLng ||
      oldDelegate.history.length != history.length ||
      oldDelegate.originLat != originLat;
}
