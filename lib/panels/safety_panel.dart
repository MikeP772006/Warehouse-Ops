import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/warehouse_state.dart';

class SafetyPanel extends StatefulWidget {
  const SafetyPanel({super.key, required this.state});

  final WarehouseState state;

  @override
  State<SafetyPanel> createState() => _SafetyPanelState();
}

class _SafetyPanelState extends State<SafetyPanel> {
  late final TextEditingController _workerNameCtrl;
  late final TextEditingController _workerIdCtrl;
  late final TextEditingController _medicalPhoneCtrl;

  @override
  void initState() {
    super.initState();
    _workerNameCtrl = TextEditingController(text: widget.state.workerName);
    _workerIdCtrl = TextEditingController(text: widget.state.workerId);
    _medicalPhoneCtrl = TextEditingController(
      text: widget.state.medicalTeamPhone,
    );
  }

  @override
  void dispose() {
    _workerNameCtrl.dispose();
    _workerIdCtrl.dispose();
    _medicalPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    await widget.state.updateSettings(
      workerName: _workerNameCtrl.text,
      workerId: _workerIdCtrl.text,
      medicalTeamPhone: _medicalPhoneCtrl.text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Worker & Medical Team WhatsApp settings saved.'),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = widget.state;
    final gyroRatio =
        (state.gyroMagnitude / state.fallThreshold).clamp(0.0, 1.0);
    final dbRatio =
        (state.currentDecibels / state.bangThresholdDb).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // --- Master Fall Detection & Multi-Sensor Fusion Card ---
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: Icon(
                  state.fallDetectionEnabled
                      ? Icons.health_and_safety
                      : Icons.shield_outlined,
                  color: state.fallDetectionEnabled
                      ? Colors.green
                      : theme.colorScheme.outline,
                  size: 30,
                ),
                title: const Text(
                  'Fall & Loud Bang Detection',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  state.fallDetectionEnabled
                      ? '${state.gyroStatus} • ${state.micStatus}'
                      : 'Safety monitoring is paused',
                ),
                value: state.fallDetectionEnabled,
                onChanged: state.setFallDetectionEnabled,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.sensors),
                title: const Text('Require Gyro + Loud Bang Together'),
                subtitle: Text(
                  state.requireBothGyroAndBang
                      ? 'Alert triggers only when a fall spike AND a loud impact bang happen within 4s (fewer false alarms)'
                      : 'Alert triggers on either a strong fall spike OR a loud bang independently',
                ),
                value: state.requireBothGyroAndBang,
                onChanged: state.setRequireBothGyroAndBang,
              ),
              if (state.requireBothGyroAndBang &&
                  (state.hasRecentGyroSpike || state.hasRecentLoudBang))
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.hearing, color: Colors.deepOrange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.hasRecentGyroSpike
                              ? 'Fall motion detected — listening 4s for loud impact bang...'
                              : 'Loud bang heard — checking 4s window for fall motion...',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // --- Microphone (Loud Bang) Telemetry Card ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      state.micListening ? Icons.mic : Icons.mic_off,
                      color: state.micListening
                          ? Colors.green
                          : theme.colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Microphone Loud Bang Detector',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: state.micListening
                          ? state.stopMicrophoneMonitoring
                          : state.startMicrophoneMonitoring,
                      child: Text(state.micListening ? 'Pause Mic' : 'Enable Mic'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sound Level: ${state.currentDecibels.toStringAsFixed(1)} dB',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Peak: ${state.peakDecibels.toStringAsFixed(1)} dB • Trigger: ${state.bangThresholdDb.toStringAsFixed(0)} dB',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: dbRatio,
                    minHeight: 10,
                    color: dbRatio > 0.9
                        ? Colors.red
                        : dbRatio > 0.7
                            ? Colors.orange
                            : Colors.teal,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Loud Bang Threshold (${state.bangThresholdDb.toStringAsFixed(0)} dB — higher = louder bang required)',
                  style: theme.textTheme.labelMedium,
                ),
                Slider(
                  value: state.bangThresholdDb,
                  min: 65.0,
                  max: 110.0,
                  divisions: 45,
                  label: '${state.bangThresholdDb.toStringAsFixed(0)} dB',
                  onChanged: state.setBangThresholdDb,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Live Gyroscope Telemetry & Sparkline ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Live Gyroscope Telemetry',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: state.resetPeaks,
                      child: Text(
                        'Peak: ${state.peakGyro.toStringAsFixed(2)} rad/s',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: _AxisBadge(axis: 'X', value: state.gyroX)),
                    const SizedBox(width: 8),
                    Expanded(child: _AxisBadge(axis: 'Y', value: state.gyroY)),
                    const SizedBox(width: 8),
                    Expanded(child: _AxisBadge(axis: 'Z', value: state.gyroZ)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Angular Magnitude: ${state.gyroMagnitude.toStringAsFixed(2)} rad/s',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Threshold: ${state.fallThreshold.toStringAsFixed(1)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: gyroRatio,
                    minHeight: 10,
                    color: gyroRatio > 0.8
                        ? Colors.red
                        : gyroRatio > 0.5
                            ? Colors.orange
                            : theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 95,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _GyroChartPainter(
                      samples: state.gyroHistory,
                      threshold: state.fallThreshold,
                      lineColor: theme.colorScheme.primary,
                      thresholdColor: theme.colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Fall Sensitivity Threshold (${state.fallThreshold.toStringAsFixed(1)} rad/s — higher = less sensitive)',
                  style: theme.textTheme.labelMedium,
                ),
                Slider(
                  value: state.fallThreshold,
                  min: 6.0,
                  max: 25.0,
                  divisions: 38,
                  label: '${state.fallThreshold.toStringAsFixed(1)} rad/s',
                  onChanged: state.setFallThreshold,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                      ),
                      onPressed: () => state.triggerFallAlert(),
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: const Text('Simulate Fall + Bang'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => state.sendMedicalWhatsAppAlert(),
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('Test WhatsApp Alert'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Medical Team WhatsApp & Worker Profile ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company Medical Team WhatsApp',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'When a fall + loud bang is detected and not cancelled within 10s, WhatsApp opens with an emergency alert & GPS coordinates.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _medicalPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText:
                        'Medical Team WhatsApp Number (with country code)',
                    hintText: '+15551234567',
                    prefixIcon: Icon(Icons.local_hospital_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _workerNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Worker Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _workerIdCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Worker ID',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _saveSettings,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save Settings'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // --- Recent Incident Log ---
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fall Alert History',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                if (state.incidents.isEmpty)
                  Text(
                    'No fall events recorded this shift.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  ...state.incidents.take(5).map(
                        (incident) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            incident.status.contains('WhatsApp')
                                ? Icons.emergency_share
                                : Icons.check_circle_outline,
                            color: incident.status.contains('WhatsApp')
                                ? Colors.red
                                : Colors.green,
                          ),
                          title: Text(incident.status),
                          subtitle: Text(
                            '${_formatTime(incident.timestamp)} • ${incident.triggerReason}\n'
                            '${incident.zone}',
                          ),
                          isThreeLine: true,
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AxisBadge extends StatelessWidget {
  const _AxisBadge({required this.axis, required this.value});

  final String axis;
  final double value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            'Axis $axis',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value.toStringAsFixed(2),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _GyroChartPainter extends CustomPainter {
  _GyroChartPainter({
    required this.samples,
    required this.threshold,
    required this.lineColor,
    required this.thresholdColor,
  });

  final List<double> samples;
  final double threshold;
  final Color lineColor;
  final Color thresholdColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.black.withValues(alpha: 0.04);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      bgPaint,
    );

    final maxY = math.max(threshold * 1.35, 16.0);

    // Threshold horizontal line
    final thresholdY = size.height * (1 - (threshold / maxY).clamp(0.0, 1.0));
    canvas.drawLine(
      Offset(0, thresholdY),
      Offset(size.width, thresholdY),
      Paint()
        ..color = thresholdColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.5,
    );

    if (samples.length < 2) return;

    final path = Path();
    for (int i = 0; i < samples.length; i++) {
      final x = (i / (samples.length - 1)) * size.width;
      final normalized = (samples[i] / maxY).clamp(0.0, 1.0);
      final y = size.height * (1 - normalized);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _GyroChartPainter oldDelegate) => true;
}
