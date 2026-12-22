import 'package:flutter_test/flutter_test.dart';

import 'package:veyak/ui/studio_ui.dart';

/// Reproduces the response panel's wrap-toggle layout: the body sits in a
/// vertical scroll view; wrap-off nests it in a horizontal scroll view
/// (unbounded width). StudioSelectableText must size itself in both modes
/// without throwing "infinite size during layout".
void main() {
  testWidgets('selectable text survives wrap toggle in scroll views',
      (tester) async {
    final span = TextSpan(
      style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
      text: List.generate(
              40, (i) => '{"key_$i": "a fairly long value to wrap $i"}')
          .join('\n'),
    );

    await tester.pumpWidget(_Harness(span: span));
    await tester.pumpAndSettle();

    // wrap off → horizontal scroll (unbounded width)
    await tester.tap(find.text('Wrap'));
    await tester.pumpAndSettle();

    // wrap back on → vertical scroll (unbounded height)
    await tester.tap(find.text('Wrap'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

class _Harness extends StatefulWidget {
  final TextSpan span;
  const _Harness({required this.span});

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  bool _wrap = true;

  @override
  Widget build(BuildContext context) {
    final t = StudioTheme.defaultDark;
    final content = Container(
      width: _wrap ? double.infinity : null,
      padding: const EdgeInsets.all(12),
      color: t.bg,
      child: StudioSelectableText.rich(widget.span),
    );

    return CupertinoApp(
      theme: t.toCupertinoThemeData(),
      home: StudioThemeScope(
        tokens: t,
        child: Column(
          children: [
            GestureDetector(
              onTap: () => setState(() => _wrap = !_wrap),
              child: const Text('Wrap'),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: _wrap
                    ? content
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: content,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
