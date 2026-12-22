import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:veyak/ui/studio_ui.dart';

Widget _wrap(Widget child) {
  return CupertinoApp(
    theme: StudioTheme.defaultDark.toCupertinoThemeData(),
    home: StudioThemeScope(
      tokens: StudioTheme.defaultDark,
      child: Center(child: SizedBox(width: 400, child: child)),
    ),
  );
}

void main() {
  testWidgets('StudioSelectableText supports drag selection',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(StudioSelectableText('hello world, select me please')),
    );

    final rect = tester.getRect(find.byType(StudioSelectableText));
    final gesture = await tester.startGesture(
      rect.centerLeft + const Offset(4, 0),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(rect.centerRight - const Offset(4, 0));
    await gesture.up();
    await tester.pump();

    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(
      editable.controller.selection.isCollapsed,
      isFalse,
      reason: 'dragging across the text should create a selection',
    );
    expect(editable.controller.selection.textInside(
        editable.controller.text), isNotEmpty);
  });

  testWidgets('StudioSelectableText focuses on tap so Cmd+C can copy',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(StudioSelectableText('tap to focus me')),
    );

    await tester.tap(find.byType(StudioSelectableText));
    await tester.pump();

    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(editable.focusNode.hasFocus, isTrue);
  });

  testWidgets('StudioSelectableText right-click shows the copy menu',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(StudioSelectableText('right click me')),
    );

    await tester.tap(
      find.byType(StudioSelectableText),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    expect(
      tester.takeException(),
      isNull,
      reason: 'the context menu must build without missing localizations',
    );
  });

  testWidgets('StudioField focuses on tap', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(const StudioField(hint: 'Enter URL')),
    );

    await tester.tap(find.byType(StudioField));
    await tester.pump();

    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(
      editable.focusNode.hasFocus,
      isTrue,
      reason: 'tapping a field should focus it',
    );
  });
}
