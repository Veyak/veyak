import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:veyak/ui/studio_ui.dart';

void main() {
  Widget harness(Widget child) {
    return CupertinoApp(
      theme: StudioTheme.defaultDark.toCupertinoThemeData(),
      home: StudioThemeScope(
        tokens: StudioTheme.defaultDark,
        child: Center(child: child),
      ),
    );
  }

  testWidgets('tooltip hides when the cursor exits before the frame',
      (tester) async {
    await tester.pumpWidget(harness(
      const StudioTooltip(
        message: 'stale tip',
        child: SizedBox(width: 100, height: 40, child: Text('target')),
      ),
    ));

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await tester.pump();

    // Enter and exit within the same frame — the deferred insertion must
    // not fire after the exit.
    await gesture.moveTo(tester.getCenter(find.text('target')));
    await gesture.moveTo(Offset.zero);
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();

    expect(find.text('stale tip'), findsNothing);
  });

  testWidgets('moving between tooltips never leaves a stale one',
      (tester) async {
    await tester.pumpWidget(harness(
      const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StudioTooltip(
            message: 'tip A',
            child: SizedBox(width: 100, height: 40, child: Text('A')),
          ),
          SizedBox(width: 20),
          StudioTooltip(
            message: 'tip B',
            child: SizedBox(width: 100, height: 40, child: Text('B')),
          ),
        ],
      ),
    ));

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await tester.pump();

    // Hover A → tip A shows (insertion is deferred one frame).
    await gesture.moveTo(tester.getCenter(find.text('A')));
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();
    expect(find.text('tip A'), findsOneWidget);

    // Move to B → tip A hides, tip B shows.
    await gesture.moveTo(tester.getCenter(find.text('B')));
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();
    expect(find.text('tip A'), findsNothing);
    expect(find.text('tip B'), findsOneWidget);

    // Move away → everything hides.
    await gesture.moveTo(Offset.zero);
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();
    expect(find.text('tip A'), findsNothing);
    expect(find.text('tip B'), findsNothing);
  });
}
