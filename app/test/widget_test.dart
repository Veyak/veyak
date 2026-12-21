import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:veyak/state/varta_store.dart';
import 'package:veyak/state/workspace_store.dart';

import 'package:veyak/ui/studio_ui.dart';
import 'package:veyak/widgets/empty_state.dart';

void main() {
  testWidgets('StudioEmptyState renders studio title and protocol cards',
      (WidgetTester tester) async {
    final wsStore = WorkspaceStore();
    final store = VartaStore(workspaceStore: wsStore);
    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: ChangeNotifierProvider<VartaStore>.value(
            value: store,
            child: const StudioEmptyState(),
          ),
        ),
      ),
    );

    expect(find.text('Veyak'), findsOneWidget);
    expect(find.text('HTTP Request'), findsOneWidget);
    expect(find.text('WebSocket'), findsOneWidget);
    expect(find.text('GraphQL'), findsOneWidget);
    expect(find.text('gRPC Call'), findsOneWidget);
  });
}
