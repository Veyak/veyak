import 'package:provider/provider.dart';

import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Fresh Studio empty state — brand hero plus protocol quick-start cards.
class StudioEmptyState extends StatelessWidget {
  const StudioEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();

    return Container(
      color: t.bg,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: t.primary.withAlpha(70),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  'assets/icon.png',
                  width: 54,
                  height: 54,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Veyak',
              style: TextStyle(
                color: t.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Blazing-fast, offline-first multi-protocol API studio.',
              style: TextStyle(color: t.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 26),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                _ProtocolCard(
                  title: 'HTTP Request',
                  subtitle: 'REST APIs',
                  icon: CupertinoIcons.globe,
                  color: t.methodGet,
                  onTap: () => varta.newTab(RequestProtocol.rest),
                ),
                _ProtocolCard(
                  title: 'WebSocket',
                  subtitle: 'Live sockets',
                  icon: CupertinoIcons.bolt_horizontal,
                  color: t.methodWs,
                  onTap: () => varta.newTab(RequestProtocol.ws),
                ),
                _ProtocolCard(
                  title: 'GraphQL',
                  subtitle: 'Queries & subs',
                  icon: CupertinoIcons.hexagon,
                  color: t.methodGraphql,
                  onTap: () => varta.newTab(RequestProtocol.graphql),
                ),
                _ProtocolCard(
                  title: 'gRPC Call',
                  subtitle: 'Protobuf RPCs',
                  icon: CupertinoIcons.arrow_left_right,
                  color: t.methodGrpc,
                  onTap: () => varta.newTab(RequestProtocol.grpc),
                ),
              ],
            ),
            const SizedBox(height: 18),
            StudioButton(
              label: 'Import from Postman, Insomnia, Yaak…',
              icon: CupertinoIcons.square_arrow_down,
              kind: StudioButtonKind.ghost,
              compact: true,
              onPressed: () => varta.openImportModal(),
            ),
            const SizedBox(height: 22),
            Text(
              'Ctrl+K command palette  ·  Ctrl+T new tab  ·  Ctrl+Enter send',
              style: TextStyle(color: t.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProtocolCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ProtocolCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_ProtocolCard> createState() => _ProtocolCardState();
}

class _ProtocolCardState extends State<_ProtocolCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 150,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : t.panel,
            borderRadius: BorderRadius.circular(t.radiusLg),
            border: Border.all(
              color: _hover ? widget.color.withAlpha(140) : t.borderMuted,
            ),
            boxShadow: _hover
                ? [
                    BoxShadow(
                      color: widget.color.withAlpha(30),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: widget.color.withAlpha(28),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(widget.icon, size: 15, color: widget.color),
              ),
              const SizedBox(height: 10),
              Text(
                widget.title,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.subtitle,
                style: TextStyle(color: t.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
