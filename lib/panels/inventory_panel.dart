import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/inventory_item.dart';
import '../services/warehouse_state.dart';

class InventoryPanel extends StatefulWidget {
  const InventoryPanel({super.key, required this.state});

  final WarehouseState state;

  @override
  State<InventoryPanel> createState() => _InventoryPanelState();
}

class _InventoryPanelState extends State<InventoryPanel> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
  );

  bool _scannerPaused = false;
  bool _torchOn = false;
  String? _lastScannedCode;
  DateTime? _lastScanTime;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  void _handleDetection(BarcodeCapture capture) {
    if (_scannerPaused) return;
    final now = DateTime.now();

    for (final barcode in capture.barcodes) {
      final rawValue = barcode.rawValue;
      if (rawValue == null || rawValue.trim().isEmpty) continue;

      final isDuplicate = _lastScannedCode == rawValue &&
          _lastScanTime != null &&
          now.difference(_lastScanTime!).inMilliseconds < 2000;
      if (isDuplicate) continue;

      _lastScannedCode = rawValue;
      _lastScanTime = now;

      final item = widget.state.recordScan(
        rawValue,
        format: barcode.format.name.toUpperCase(),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Scanned ${item.code} (${item.format}) • Qty: ${item.quantity} • ${item.zone}',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      break;
    }
  }

  Future<void> _togglePause() async {
    setState(() => _scannerPaused = !_scannerPaused);
    if (_scannerPaused) {
      await _scannerController.stop();
    } else {
      await _scannerController.start();
    }
  }

  Future<void> _toggleTorch() async {
    await _scannerController.toggleTorch();
    if (mounted) {
      setState(() => _torchOn = !_torchOn);
    }
  }

  Future<void> _showManualEntryDialog() async {
    final codeController = TextEditingController();
    final nameController = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Manual Product Entry'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeController,
              decoration: const InputDecoration(
                labelText: 'QR / Barcode Value',
                hintText: 'e.g. 8991234567890',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Product Name (optional)',
                hintText: 'e.g. Hydraulic Valve Box',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add to Inventory'),
          ),
        ],
      ),
    );

    if (submitted == true && codeController.text.trim().isNotEmpty) {
      widget.state.recordScan(
        codeController.text.trim(),
        format: 'MANUAL',
        customName: nameController.text.trim(),
      );
    }
  }

  Future<void> _showRenameDialog(InventoryItem item) async {
    final controller = TextEditingController(text: item.name);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Rename ${item.code}'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Product Name',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true && controller.text.trim().isNotEmpty) {
      widget.state.renameItem(item.code, controller.text.trim());
    }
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

    return Column(
      children: [
        // --- Camera Scanner Section ---
        SizedBox(
          height: 240,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_scannerPaused)
                Container(
                  color: Colors.black87,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off,
                        color: Colors.white70,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Camera Scanner Paused',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                )
              else
                MobileScanner(
                  controller: _scannerController,
                  onDetect: _handleDetection,
                  errorBuilder: (context, error) => Container(
                    color: Colors.black87,
                    padding: const EdgeInsets.all(16),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.amber,
                          size: 36,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Camera unavailable (${error.errorCode.name})',
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Use "Manual Entry" below to test inventory logging.',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),

              // Scan frame overlay
              if (!_scannerPaused)
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 210,
                      height: 130,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: theme.colorScheme.primaryContainer,
                          width: 2.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),

              // Top overlay controls
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.qr_code_scanner,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Camera Sensor • QR / Barcode',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    IconButton.filledTonal(
                      onPressed: _scannerPaused ? null : _toggleTorch,
                      tooltip: 'Toggle Flash',
                      icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      onPressed: _scannerPaused
                          ? null
                          : () => _scannerController.switchCamera(),
                      tooltip: 'Switch Camera',
                      icon: const Icon(Icons.cameraswitch),
                    ),
                  ],
                ),
              ),

              // Bottom overlay controls
              Positioned(
                bottom: 10,
                left: 12,
                right: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _togglePause,
                      icon: Icon(_scannerPaused ? Icons.play_arrow : Icons.pause),
                      label: Text(_scannerPaused ? 'Resume' : 'Pause'),
                    ),
                    FilledButton.icon(
                      onPressed: _showManualEntryDialog,
                      icon: const Icon(Icons.add_box_outlined),
                      label: const Text('Manual Entry'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // --- Daily Inventory Summary Bar ---
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: _SummaryMetric(
                  label: 'Unique SKUs',
                  value: '${state.totalUniqueItems}',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryMetric(
                  label: 'Total Units',
                  value: '${state.totalUnits}',
                  icon: Icons.layers_outlined,
                ),
              ),
              const SizedBox(width: 8),
              if (state.items.isNotEmpty)
                IconButton.outlined(
                  tooltip: 'Clear Daily Inventory',
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Clear Daily Inventory?'),
                        content: const Text(
                          'This removes all scanned items from today\'s log.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () {
                              state.clearInventory();
                              Navigator.pop(context);
                            },
                            child: const Text('Clear All'),
                          ),
                        ],
                      ),
                    );
                  },
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
            ],
          ),
        ),

        // --- Scanned Items List ---
        Expanded(
          child: state.items.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.qr_code_2,
                          size: 48,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No products scanned today',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Point the camera at a QR code or barcode, or tap "Manual Entry" to log inventory.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: state.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = state.items[index];
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        onTap: () => _showRenameDialog(item),
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text(
                            '${item.quantity}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        title: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Code: ${item.code} (${item.format})\n'
                          '${item.zone} • ${_formatTime(item.lastScannedAt)}',
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Decrease quantity',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () =>
                                  state.adjustQuantity(item.code, -1),
                            ),
                            IconButton(
                              tooltip: 'Increase quantity',
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () =>
                                  state.adjustQuantity(item.code, 1),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
