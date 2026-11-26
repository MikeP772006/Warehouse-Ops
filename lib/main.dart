import 'package:material_ui/material_ui.dart';

import 'panels/inventory_panel.dart';
import 'panels/location_panel.dart';
import 'panels/safety_panel.dart';
import 'services/warehouse_state.dart';
import 'widgets/fall_alert_overlay.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WarehouseOpsApp());
}

class WarehouseOpsApp extends StatelessWidget {
  const WarehouseOpsApp({
    super.key,
    this.state,
    this.startSensors = true,
  });

  final WarehouseState? state;
  final bool startSensors;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Warehouse Ops',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B57D0),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: WarehouseHomePage(
        externalState: state,
        startSensors: startSensors,
      ),
    );
  }
}

class WarehouseHomePage extends StatefulWidget {
  const WarehouseHomePage({
    super.key,
    this.externalState,
    this.startSensors = true,
  });

  final WarehouseState? externalState;
  final bool startSensors;

  @override
  State<WarehouseHomePage> createState() => _WarehouseHomePageState();
}

class _WarehouseHomePageState extends State<WarehouseHomePage> {
  late final WarehouseState _state;
  late final bool _ownsState;
  int _selectedPanel = 0;

  @override
  void initState() {
    super.initState();
    if (widget.externalState != null) {
      _state = widget.externalState!;
      _ownsState = false;
    } else {
      _state = WarehouseState();
      _ownsState = true;
      _state.initialize(startSensors: widget.startSensors);
    }
  }

  @override
  void dispose() {
    if (_ownsState) {
      _state.dispose();
    }
    super.dispose();
  }

  static const _panelTitles = [
    'Inventory Scanner',
    'Warehouse GPS',
    'Fall Safety Guard',
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        return Stack(
          children: [
            Scaffold(
              appBar: AppBar(
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _panelTitles[_selectedPanel],
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '${_state.workerName} (${_state.workerId}) • ${_state.currentWarehouseZone}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        _state.fallDetectionEnabled
                            ? Icons.health_and_safety
                            : Icons.shield_outlined,
                        size: 16,
                        color: _state.fallDetectionEnabled
                            ? Colors.green
                            : Colors.grey,
                      ),
                      label: Text(
                        _state.fallDetectionEnabled ? 'Guard ON' : 'Guard OFF',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
              body: IndexedStack(
                index: _selectedPanel,
                children: [
                  InventoryPanel(state: _state),
                  LocationPanel(state: _state),
                  SafetyPanel(state: _state),
                ],
              ),
              bottomNavigationBar: NavigationBar(
                selectedIndex: _selectedPanel,
                onDestinationSelected: (index) {
                  setState(() => _selectedPanel = index);
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.qr_code_scanner_outlined),
                    selectedIcon: Icon(Icons.qr_code_scanner),
                    label: 'Inventory',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.location_on_outlined),
                    selectedIcon: Icon(Icons.location_on),
                    label: 'Warehouse GPS',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.health_and_safety_outlined),
                    selectedIcon: Icon(Icons.health_and_safety),
                    label: 'Fall Safety',
                  ),
                ],
              ),
            ),
            if (_state.fallAlertActive) FallAlertOverlay(state: _state),
          ],
        );
      },
    );
  }
}
