import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:veyak/ui/studio_ui.dart';

void main() {
  testWidgets('StudioSelectableText: drag selects text', (tester) async {
    const text = 'hello world this is selectable response body text';
    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: SingleChildScrollView(
            child: StudioSelectableText(text),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Drag across the text to select
    final center = tester.getCenter(find.byType(StudioSelectableText));
    final gesture = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(120, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    // The selection highlight should exist — find the EditableText and
    // check its controller has a non-collapsed selection.
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    final sel = editable.controller.selection;
    // ignore: avoid_print
    print('selection: $sel');
    expect(sel.isValid && !sel.isCollapsed, isTrue,
        reason: 'drag should produce a selection');
  });
}
