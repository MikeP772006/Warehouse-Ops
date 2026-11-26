import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:noise_meter/noise_meter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/inventory_item.dart';

class WarehouseState extends ChangeNotifier {
  static const _inventoryKey = 'daily_inventory_items_v1';
  static const _medicalPhoneKey = 'medical_team_phone_v1';
  static const _workerNameKey = 'worker_name_v1';
  static const _workerIdKey = 'worker_id_v1';
  static const _fallThresholdKey = 'fall_threshold_v2';
  static const _bangThresholdKey = 'bang_threshold_db_v1';
  static const _requireBothKey = 'require_both_gyro_and_bang_v1';

  static const Duration _fusionWindow = Duration(seconds: 4);

  // --- Inventory state ---
  final List<InventoryItem> _items = [];
  List<InventoryItem> get items => List.unmodifiable(_items);
  int get totalUniqueItems => _items.length;
  int get totalUnits => _items.fold(0, (sum, item) => sum + item.quantity);

  // --- GPS state ---
  StreamSubscription<Position>? _positionSub;
  bool _gpsTracking = false;
  bool get gpsTracking => _gpsTracking;
  String _gpsStatus = 'Not started';
  String get gpsStatus => _gpsStatus;

  double? _latitude;
  double? _longitude;
  double? _accuracy;
  double? _speed;
  double? get latitude => _latitude;
  double? get longitude => _longitude;
  double? get accuracy => _accuracy;
  double? get speed => _speed;

  // Origin reference for mapping GPS lat/lng into a 40m x 40m warehouse grid
  double? _originLat;
  double? _originLng;
  double? get originLat => _originLat;
  double? get originLng => _originLng;

  final List<WarehousePoint> _locationHistory = [];
  List<WarehousePoint> get locationHistory =>
      List.unmodifiable(_locationHistory);

  // --- Gyroscope & Fall Detection state ---
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  bool _fallDetectionEnabled = true;
  bool get fallDetectionEnabled => _fallDetectionEnabled;
  String _gyroStatus = 'Initializing...';
  String get gyroStatus => _gyroStatus;

  double _gyroX = 0;
  double _gyroY = 0;
  double _gyroZ = 0;
  double _gyroMagnitude = 0;
  double _peakGyro = 0;
  double get gyroX => _gyroX;
  double get gyroY => _gyroY;
  double get gyroZ => _gyroZ;
  double get gyroMagnitude => _gyroMagnitude;
  double get peakGyro => _peakGyro;

  final List<double> _gyroHistory = List<double>.filled(40, 0.0, growable: true);
  List<double> get gyroHistory => List.unmodifiable(_gyroHistory);

  // Less sensitive default (12.0 rad/s requires a genuine sharp tumble/drop)
  double _fallThreshold = 12.0;
  double get fallThreshold => _fallThreshold;

  // --- Microphone (Loud Bang) Detection state ---
  NoiseMeter? _noiseMeter;
  StreamSubscription<NoiseReading>? _noiseSub;
  bool _micListening = false;
  bool get micListening => _micListening;
  String _micStatus = 'Not started';
  String get micStatus => _micStatus;

  double _currentDecibels = 0;
  double _peakDecibels = 0;
  double _bangThresholdDb = 85.0; // dB threshold for a loud impact bang
  double get currentDecibels => _currentDecibels;
  double get peakDecibels => _peakDecibels;
  double get bangThresholdDb => _bangThresholdDb;

  // When true, requires BOTH a gyroscope fall spike AND a loud mic bang within 4s.
  // When false, either sensor crossing its threshold independently triggers the alert.
  bool _requireBothGyroAndBang = true;
  bool get requireBothGyroAndBang => _requireBothGyroAndBang;

  DateTime? _lastGyroSpikeAt;
  double _lastGyroSpikeValue = 0;
  DateTime? _lastBangAt;
  double _lastBangDb = 0;

  bool get hasRecentGyroSpike =>
      _lastGyroSpikeAt != null &&
      DateTime.now().difference(_lastGyroSpikeAt!) <= _fusionWindow;

  bool get hasRecentLoudBang =>
      _lastBangAt != null &&
      DateTime.now().difference(_lastBangAt!) <= _fusionWindow;

  bool _fallAlertActive = false;
  bool get fallAlertActive => _fallAlertActive;
  int _fallCountdown = 10;
  int get fallCountdown => _fallCountdown;
  Timer? _countdownTimer;
  DateTime? _lastFallTrigger;
  double _activeAlertPeakGyro = 0;
  double _activeAlertPeakDb = 0;
  String _activeAlertReason = 'Fall detected';
  String get activeAlertReason => _activeAlertReason;

  // --- Worker & Medical Team settings ---
  String _workerName = 'Alex Rivera';
  String _workerId = 'WH-204';
  String _medicalTeamPhone = '+15551234567';
  String get workerName => _workerName;
  String get workerId => _workerId;
  String get medicalTeamPhone => _medicalTeamPhone;

  final List<FallIncident> _incidents = [];
  List<FallIncident> get incidents => List.unmodifiable(_incidents);

  String? _lastAlertFeedback;
  String? get lastAlertFeedback => _lastAlertFeedback;

  Future<void> initialize({bool startSensors = true}) async {
    await _loadPreferences();
    if (startSensors) {
      startGyroscopeMonitoring();
      await startGpsTracking();
      await startMicrophoneMonitoring();
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawItems = prefs.getString(_inventoryKey);
      if (rawItems != null && rawItems.isNotEmpty) {
        final decoded = jsonDecode(rawItems) as List<dynamic>;
        _items
          ..clear()
          ..addAll(
            decoded.map(
              (entry) => InventoryItem.fromJson(entry as Map<String, dynamic>),
            ),
          );
      }
      _medicalTeamPhone =
          prefs.getString(_medicalPhoneKey) ?? _medicalTeamPhone;
      _workerName = prefs.getString(_workerNameKey) ?? _workerName;
      _workerId = prefs.getString(_workerIdKey) ?? _workerId;
      _fallThreshold =
          (prefs.getDouble(_fallThresholdKey) ?? _fallThreshold).clamp(6.0, 25.0);
      _bangThresholdDb =
          (prefs.getDouble(_bangThresholdKey) ?? _bangThresholdDb)
              .clamp(65.0, 110.0);
      _requireBothGyroAndBang =
          prefs.getBool(_requireBothKey) ?? _requireBothGyroAndBang;
      notifyListeners();
    } catch (_) {
      // Ignore storage errors in restricted/test environments.
    }
  }

  Future<void> _saveInventory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _inventoryKey,
        jsonEncode(_items.map((item) => item.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> updateSettings({
    required String workerName,
    required String workerId,
    required String medicalTeamPhone,
  }) async {
    _workerName =
        workerName.trim().isEmpty ? 'Warehouse Worker' : workerName.trim();
    _workerId = workerId.trim().isEmpty ? 'WH-001' : workerId.trim();
    _medicalTeamPhone = medicalTeamPhone.trim();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_workerNameKey, _workerName);
      await prefs.setString(_workerIdKey, _workerId);
      await prefs.setString(_medicalPhoneKey, _medicalTeamPhone);
    } catch (_) {}
  }

  Future<void> setFallThreshold(double value) async {
    _fallThreshold = value.clamp(6.0, 25.0);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_fallThresholdKey, _fallThreshold);
    } catch (_) {}
  }

  Future<void> setBangThresholdDb(double value) async {
    _bangThresholdDb = value.clamp(65.0, 110.0);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_bangThresholdKey, _bangThresholdDb);
    } catch (_) {}
  }

  Future<void> setRequireBothGyroAndBang(bool value) async {
    _requireBothGyroAndBang = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_requireBothKey, _requireBothGyroAndBang);
    } catch (_) {}
  }

  // --- Inventory methods ---
  InventoryItem recordScan(
    String rawCode, {
    String format = 'QR/Barcode',
    String? customName,
  }) {
    final code = rawCode.trim();
    final now = DateTime.now();
    final zone = currentWarehouseZone;
    final existingIndex = _items.indexWhere((item) => item.code == code);

    if (existingIndex != -1) {
      final existing = _items[existingIndex];
      existing.quantity += 1;
      existing.zone = zone;
      existing.lastScannedAt = now;
      existing.latitude = _latitude;
      existing.longitude = _longitude;
      _items.removeAt(existingIndex);
      _items.insert(0, existing);
      notifyListeners();
      _saveInventory();
      return existing;
    }

    final newItem = InventoryItem(
      code: code,
      format: format,
      name: (customName != null && customName.trim().isNotEmpty)
          ? customName.trim()
          : 'SKU-$code',
      quantity: 1,
      zone: zone,
      lastScannedAt: now,
      latitude: _latitude,
      longitude: _longitude,
    );
    _items.insert(0, newItem);
    notifyListeners();
    _saveInventory();
    return newItem;
  }

  void adjustQuantity(String code, int delta) {
    final index = _items.indexWhere((item) => item.code == code);
    if (index == -1) return;
    final updated = _items[index].quantity + delta;
    if (updated <= 0) {
      _items.removeAt(index);
    } else {
      _items[index].quantity = updated;
      _items[index].lastScannedAt = DateTime.now();
    }
    notifyListeners();
    _saveInventory();
  }

  void renameItem(String code, String newName) {
    final index = _items.indexWhere((item) => item.code == code);
    if (index == -1 || newName.trim().isEmpty) return;
    _items[index].name = newName.trim();
    notifyListeners();
    _saveInventory();
  }

  void clearInventory() {
    _items.clear();
    notifyListeners();
    _saveInventory();
  }

  // --- GPS methods ---
  Future<void> startGpsTracking() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _gpsStatus = 'Location services disabled';
        _gpsTracking = false;
        notifyListeners();
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _gpsStatus = 'Location permission denied';
        _gpsTracking = false;
        notifyListeners();
        return;
      }

      if (permission == LocationPermission.deniedForever) {
        _gpsStatus = 'Location permission permanently denied';
        _gpsTracking = false;
        notifyListeners();
        return;
      }

      _gpsStatus = 'Acquiring GPS fix...';
      _gpsTracking = true;
      notifyListeners();

      await _positionSub?.cancel();
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 1,
        ),
      ).listen(
        (Position pos) {
          _updateLocation(
            lat: pos.latitude,
            lng: pos.longitude,
            accuracy: pos.accuracy,
            speed: pos.speed,
            status: 'Live GPS Active',
          );
        },
        onError: (Object error) {
          _gpsStatus = 'GPS error: $error';
          _gpsTracking = false;
          notifyListeners();
        },
      );
    } catch (e) {
      _gpsStatus = 'GPS unavailable on this device';
      _gpsTracking = false;
      notifyListeners();
    }
  }

  Future<void> stopGpsTracking() async {
    await _positionSub?.cancel();
    _positionSub = null;
    _gpsTracking = false;
    _gpsStatus = 'Tracking paused';
    notifyListeners();
  }

  void calibrateWarehouseOrigin() {
    if (_latitude != null && _longitude != null) {
      _originLat = _latitude;
      _originLng = _longitude;
      _locationHistory.clear();
      _locationHistory.add(
        WarehousePoint(
          latitude: _latitude!,
          longitude: _longitude!,
          timestamp: DateTime.now(),
        ),
      );
      notifyListeners();
    }
  }

  void simulateWarehouseWalk() {
    final rng = math.Random();
    _originLat ??= 37.421998;
    _originLng ??= -122.084000;
    final currentLat = _latitude ?? _originLat!;
    final currentLng = _longitude ?? _originLng!;
    final dLat = (rng.nextDouble() - 0.5) * 0.00012;
    final dLng = (rng.nextDouble() - 0.5) * 0.00012;
    final nextLat = (currentLat + dLat).clamp(
      _originLat! - 0.00018,
      _originLat! + 0.00018,
    );
    final nextLng = (currentLng + dLng).clamp(
      _originLng! - 0.00022,
      _originLng! + 0.00022,
    );
    _updateLocation(
      lat: nextLat,
      lng: nextLng,
      accuracy: 3.5,
      speed: 1.2,
      status: 'Simulated Warehouse GPS',
    );
  }

  void _updateLocation({
    required double lat,
    required double lng,
    required double accuracy,
    required double speed,
    required String status,
  }) {
    _originLat ??= lat;
    _originLng ??= lng;
    _latitude = lat;
    _longitude = lng;
    _accuracy = accuracy;
    _speed = speed < 0 ? 0 : speed;
    _gpsStatus = status;

    _locationHistory.add(
      WarehousePoint(latitude: lat, longitude: lng, timestamp: DateTime.now()),
    );
    if (_locationHistory.length > 50) {
      _locationHistory.removeAt(0);
    }
    notifyListeners();
  }

  /// Relative position in meters from warehouse origin (x: east/west, y: north/south).
  (double dxMeters, double dyMeters) get relativeWarehouseMeters {
    if (_latitude == null ||
        _longitude == null ||
        _originLat == null ||
        _originLng == null) {
      return (0.0, 0.0);
    }
    const metersPerDegLat = 111320.0;
    final metersPerDegLng =
        111320.0 * math.cos(_originLat! * math.pi / 180.0);
    final dx = (_longitude! - _originLng!) * metersPerDegLng;
    final dy = (_latitude! - _originLat!) * metersPerDegLat;
    return (dx, dy);
  }

  String get currentWarehouseZone {
    if (_latitude == null || _longitude == null) {
      return 'Zone A - Receiving (No GPS)';
    }
    final (dx, dy) = relativeWarehouseMeters;
    if (dx <= 0 && dy >= 0) return 'Zone A - Receiving';
    if (dx > 0 && dy >= 0) return 'Zone B - Storage Racks';
    if (dx <= 0 && dy < 0) return 'Zone C - Packing';
    return 'Zone D - Dispatch';
  }

  // --- Gyroscope Monitoring ---
  void startGyroscopeMonitoring() {
    _gyroSub?.cancel();
    try {
      _gyroStatus = 'Gyroscope Active';
      _gyroSub = gyroscopeEventStream().listen(
        (GyroscopeEvent event) {
          onGyroscopeSample(event.x, event.y, event.z);
        },
        onError: (Object error) {
          _gyroStatus = 'Gyroscope unavailable ($error)';
          notifyListeners();
        },
      );
    } catch (_) {
      _gyroStatus = 'Gyroscope unavailable on this device';
    }
    notifyListeners();
  }

  // --- Microphone (Loud Bang) Monitoring ---
  Future<void> startMicrophoneMonitoring() async {
    try {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        _micStatus = 'Microphone permission denied';
        _micListening = false;
        notifyListeners();
        return;
      }

      await _noiseSub?.cancel();
      _noiseMeter ??= NoiseMeter();
      _micStatus = 'Microphone Active';
      _micListening = true;
      notifyListeners();

      _noiseSub = _noiseMeter!.noise.listen(
        (NoiseReading reading) {
          final db = reading.maxDecibel;
          if (db.isFinite && db >= 0) {
            onNoiseSample(db);
          }
        },
        onError: (Object error) {
          _micStatus = 'Microphone error: $error';
          _micListening = false;
          notifyListeners();
        },
      );
    } catch (_) {
      _micStatus = 'Microphone unavailable on this device';
      _micListening = false;
      notifyListeners();
    }
  }

  Future<void> stopMicrophoneMonitoring() async {
    await _noiseSub?.cancel();
    _noiseSub = null;
    _micListening = false;
    _micStatus = 'Microphone paused';
    notifyListeners();
  }

  bool get _isInCooldown =>
      _lastFallTrigger != null &&
      DateTime.now().difference(_lastFallTrigger!).inSeconds < 15;

  void onGyroscopeSample(double x, double y, double z) {
    _gyroX = x;
    _gyroY = y;
    _gyroZ = z;
    _gyroMagnitude = math.sqrt(x * x + y * y + z * z);
    if (_gyroMagnitude > _peakGyro) {
      _peakGyro = _gyroMagnitude;
    }

    _gyroHistory.add(_gyroMagnitude);
    if (_gyroHistory.length > 40) {
      _gyroHistory.removeAt(0);
    }

    if (_fallDetectionEnabled &&
        !_fallAlertActive &&
        !_isInCooldown &&
        _gyroMagnitude >= _fallThreshold) {
      final now = DateTime.now();
      _lastGyroSpikeAt = now;
      _lastGyroSpikeValue = _gyroMagnitude;

      if (_requireBothGyroAndBang) {
        if (hasRecentLoudBang) {
          triggerFallAlert(
            peakReading: _lastGyroSpikeValue,
            peakDb: _lastBangDb,
            reason:
                'Gyroscope (${_lastGyroSpikeValue.toStringAsFixed(1)} rad/s) + Loud Bang (${_lastBangDb.toStringAsFixed(0)} dB)',
          );
        }
      } else {
        triggerFallAlert(
          peakReading: _gyroMagnitude,
          peakDb: _currentDecibels,
          reason:
              'Gyroscope Fall (${_gyroMagnitude.toStringAsFixed(1)} rad/s)',
        );
      }
    }

    notifyListeners();
  }

  void onNoiseSample(double decibels) {
    _currentDecibels = decibels.clamp(0.0, 130.0);
    if (_currentDecibels > _peakDecibels) {
      _peakDecibels = _currentDecibels;
    }

    if (_fallDetectionEnabled &&
        !_fallAlertActive &&
        !_isInCooldown &&
        _currentDecibels >= _bangThresholdDb) {
      final now = DateTime.now();
      _lastBangAt = now;
      _lastBangDb = _currentDecibels;

      if (_requireBothGyroAndBang) {
        if (hasRecentGyroSpike) {
          triggerFallAlert(
            peakReading: _lastGyroSpikeValue,
            peakDb: _lastBangDb,
            reason:
                'Gyroscope (${_lastGyroSpikeValue.toStringAsFixed(1)} rad/s) + Loud Bang (${_lastBangDb.toStringAsFixed(0)} dB)',
          );
        }
      } else {
        triggerFallAlert(
          peakReading: _gyroMagnitude,
          peakDb: _currentDecibels,
          reason:
              'Loud Bang Detected (${_currentDecibels.toStringAsFixed(0)} dB)',
        );
      }
    }

    notifyListeners();
  }

  void setFallDetectionEnabled(bool enabled) {
    _fallDetectionEnabled = enabled;
    notifyListeners();
  }

  void resetPeaks() {
    _peakGyro = 0;
    _peakDecibels = 0;
    notifyListeners();
  }

  void triggerFallAlert({
    double? peakReading,
    double? peakDb,
    String? reason,
  }) {
    if (_fallAlertActive) return;
    _lastFallTrigger = DateTime.now();
    _lastGyroSpikeAt = null;
    _lastBangAt = null;

    _activeAlertPeakGyro =
        peakReading ?? math.max(_gyroMagnitude, _fallThreshold + 3.0);
    _activeAlertPeakDb =
        peakDb ?? math.max(_currentDecibels, _bangThresholdDb + 5.0);
    _activeAlertReason = reason ??
        'Gyroscope (${_activeAlertPeakGyro.toStringAsFixed(1)} rad/s) + Loud Bang (${_activeAlertPeakDb.toStringAsFixed(0)} dB)';

    if (_activeAlertPeakGyro > _peakGyro) {
      _peakGyro = _activeAlertPeakGyro;
    }
    if (_activeAlertPeakDb > _peakDecibels) {
      _peakDecibels = _activeAlertPeakDb;
    }
    _gyroHistory.add(_activeAlertPeakGyro);
    if (_gyroHistory.length > 40) {
      _gyroHistory.removeAt(0);
    }

    _fallAlertActive = true;
    _fallCountdown = 10;
    _lastAlertFeedback = null;
    notifyListeners();

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_fallCountdown <= 1) {
        timer.cancel();
        sendMedicalWhatsAppAlert(autoTriggered: true);
      } else {
        _fallCountdown -= 1;
        notifyListeners();
      }
    });
  }

  void cancelFallAlert() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_fallAlertActive) {
      _incidents.insert(
        0,
        FallIncident(
          timestamp: DateTime.now(),
          peakGyro: _activeAlertPeakGyro,
          peakDecibels: _activeAlertPeakDb,
          triggerReason: _activeAlertReason,
          zone: currentWarehouseZone,
          status: 'Cancelled by worker',
          latitude: _latitude,
          longitude: _longitude,
        ),
      );
    }
    _fallAlertActive = false;
    _fallCountdown = 10;
    notifyListeners();
  }

  String buildEmergencyMessage() {
    final timestamp = DateTime.now().toIso8601String();
    final locationText = (_latitude != null && _longitude != null)
        ? '${_latitude!.toStringAsFixed(6)}, ${_longitude!.toStringAsFixed(6)}\n'
            'Map: https://maps.google.com/?q=${_latitude!.toStringAsFixed(6)},${_longitude!.toStringAsFixed(6)}'
        : 'GPS fix unavailable';

    return 'EMERGENCY - FALL / IMPACT DETECTED\n'
        'Trigger: $_activeAlertReason\n'
        'Worker: $_workerName (ID: $_workerId)\n'
        'Warehouse Zone: $currentWarehouseZone\n'
        'GPS Location: $locationText\n'
        'Gyroscope Peak: ${_activeAlertPeakGyro.toStringAsFixed(2)} rad/s\n'
        'Microphone Impact: ${_activeAlertPeakDb.toStringAsFixed(1)} dB\n'
        'Time: $timestamp\n'
        'Please dispatch the company medical team immediately.';
  }

  Future<bool> sendMedicalWhatsAppAlert({bool autoTriggered = false}) async {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _fallAlertActive = false;
    _fallCountdown = 10;

    final sanitizedPhone =
        _medicalTeamPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final message = buildEmergencyMessage();
    final uri = Uri.parse(
      'https://wa.me/$sanitizedPhone?text=${Uri.encodeComponent(message)}',
    );

    bool launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }

    final status = launched
        ? (autoTriggered
            ? 'WhatsApp alert opened (auto)'
            : 'WhatsApp alert opened')
        : 'Failed to launch WhatsApp (check phone/app)';

    _lastAlertFeedback = status;
    _incidents.insert(
      0,
      FallIncident(
        timestamp: DateTime.now(),
        peakGyro:
            _activeAlertPeakGyro > 0 ? _activeAlertPeakGyro : _gyroMagnitude,
        peakDecibels:
            _activeAlertPeakDb > 0 ? _activeAlertPeakDb : _currentDecibels,
        triggerReason: _activeAlertReason,
        zone: currentWarehouseZone,
        status: status,
        latitude: _latitude,
        longitude: _longitude,
      ),
    );
    notifyListeners();
    return launched;
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _positionSub?.cancel();
    _gyroSub?.cancel();
    _noiseSub?.cancel();
    super.dispose();
  }
}
