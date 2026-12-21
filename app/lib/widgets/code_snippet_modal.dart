import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/syntax_highlighter.dart';

/// Fresh Studio code-snippet modal — generates a ready-to-paste client
/// snippet for the active request via the shared [generateCodeSnippet] util.
class CodeSnippetModal extends StatefulWidget {
  const CodeSnippetModal({super.key});

  @override
  State<CodeSnippetModal> createState() => _CodeSnippetModalState();
}

class _CodeSnippetModalState extends State<CodeSnippetModal> {
  SnippetTarget _target = SnippetTarget.curl;
  bool _copied = false;

  static const _labels = {
    SnippetTarget.curl: 'cURL',
    SnippetTarget.jsFetch: 'JavaScript fetch',
    SnippetTarget.pythonRequests: 'Python requests',
    SnippetTarget.goNetHttp: 'Go net/http',
    SnippetTarget.rustReqwest: 'Rust reqwest',
  };

  CodeLanguage get _codeLang => switch (_target) {
        SnippetTarget.curl => CodeLanguage.plain,
        SnippetTarget.jsFetch => CodeLanguage.javascript,
        SnippetTarget.pythonRequests => CodeLanguage.python,
        SnippetTarget.goNetHttp => CodeLanguage.go,
        SnippetTarget.rustReqwest => CodeLanguage.rust,
      };

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final ws = context.watch<WorkspaceStore>();
    final tab = varta.activeTab;

    final snippet = tab == null
        ? ''
        : generateCodeSnippet(tab.request, ws.activeEnvMap, _target);

    return StudioModal(
      title: 'Code snippet',
      width: 620,
      onClose: () => varta.closeCodeSnippetModal(),
      actions: [
        StudioButton(
          label: 'Close',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: () => varta.closeCodeSnippetModal(),
        ),
        const SizedBox(width: 8),
        StudioButton(
          label: _copied ? 'Copied!' : 'Copy',
          icon: CupertinoIcons.doc_on_clipboard,
          kind: StudioButtonKind.primary,
          compact: true,
          onPressed: snippet.isEmpty
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: snippet));
                  setState(() => _copied = true);
                },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final target in SnippetTarget.values)
                StudioChip(
                  label: _labels[target]!,
                  selected: _target == target,
                  onTap: () => setState(() {
                    _target = target;
                    _copied = false;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            constraints: const BoxConstraints(maxHeight: 320),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(color: t.borderMuted),
            ),
            child: SingleChildScrollView(
              child: StudioSelectableText.rich(
                SyntaxHighlighter.highlight(snippet, _codeLang, t),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
