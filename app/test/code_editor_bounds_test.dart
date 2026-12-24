import 'package:flutter_test/flutter_test.dart';

import 'package:veyak/ui/studio_ui.dart';
import 'package:veyak/widgets/code_editor.dart';

void main() {
  testWidgets('CodeEditor (expands: false) inside unbounded height',
      (tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: const SingleChildScrollView(
            child: CodeEditor(initialText: 'a\nb\nc', minHeight: 120),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('CodeEditor (expands: false) sizes to content height',
      (tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: const SingleChildScrollView(
            child: CodeEditor(initialText: 'a\nb\nc', minHeight: 120),
          ),
        ),
      ),
    );
    await tester.pump();
    // 3 lines * (13 * 1.5) + 20 padding = 78.5 < minHeight 120; the
    // AnimatedContainer's 1px border adds 2px on top.
    expect(tester.getSize(find.byType(CodeEditor)).height, 122);
  });

  testWidgets('CodeEditor (expands: true) fills bounded parent',
      (tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: const Center(
            child: SizedBox(
              width: 400,
              height: 300,
              child: CodeEditor(initialText: 'a\nb', expands: true),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(CodeEditor)).height, 300);
  });
}
