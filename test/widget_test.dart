import 'package:flutter_test/flutter_test.dart';

import 'package:flutterproject/main.dart';
import 'package:flutterproject/services/warehouse_state.dart';

void main() {
  testWidgets(
      'Switches across all 3 panels and verifies gyro + loud bang fall fusion',
      (WidgetTester tester) async {
    final state = WarehouseState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      WarehouseOpsApp(state: state, startSensors: false),
    );

    // Panel 1: Inventory Scanner
    expect(find.text('Inventory Scanner'), findsOneWidget);
    state.recordScan('QR-1001', format: 'QR', customName: 'Steel Bolts');
    state.recordScan('QR-1001', format: 'QR');
    await tester.pump();
    expect(find.text('Steel Bolts'), findsOneWidget);
    expect(find.text('2'), findsWidgets);

    // Panel 2: Warehouse GPS
    await tester.tap(find.text('Warehouse GPS'));
    await tester.pumpAndSettle();
    expect(find.text('Warehouse GPS Tracker'), findsOneWidget);

    // Panel 3: Fall Safety
    await tester.tap(find.text('Fall Safety'));
    await tester.pumpAndSettle();
    expect(find.text('Fall & Loud Bang Detection'), findsOneWidget);

    // Moderate motion (below 12.0 rad/s) should NOT trigger alert
    state.onGyroscopeSample(5.0, 4.0, 3.0);
    await tester.pump();
    expect(find.text('FALL DETECTED!'), findsNothing);

    // Strong fall rotation alone (fusion ON) waits for loud bang
    state.onGyroscopeSample(10.0, 8.0, 4.0);
    await tester.pump();
    expect(find.text('FALL DETECTED!'), findsNothing);

    // Loud bang detected on microphone within 4s -> triggers Fall Alert overlay!
    state.onNoiseSample(92.0);
    await tester.pump();
    expect(find.text('FALL DETECTED!'), findsOneWidget);

    // Cancel alert cleanly
    await tester.tap(find.text("I'm OK — Cancel Alert"));
    await tester.pump();
    expect(find.text('FALL DETECTED!'), findsNothing);
  });
}
