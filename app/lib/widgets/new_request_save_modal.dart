import 'package:provider/provider.dart';

import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Fresh Studio "save new request" modal — pick a collection (and optional
/// folder) and give the request a name.
class NewRequestSaveModal extends StatefulWidget {
  const NewRequestSaveModal({super.key});

  @override
  State<NewRequestSaveModal> createState() => _NewRequestSaveModalState();
}

class _NewRequestSaveModalState extends State<NewRequestSaveModal> {
  late final TextEditingController _name;
  String? _collectionId;
  String? _folderId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final varta = context.read<VartaStore>();
    final tab = varta.activeTab;
    _name = TextEditingController(
      text: tab == null ? '' : requestName(tab.request),
    );
    final ws = context.read<WorkspaceStore>();
    _collectionId = ws.activeCollectionId ??
        (ws.collections.isNotEmpty ? ws.collections.first.id : null);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();

    final tree = ws.allWorkspaceTrees
        .where((tr) => tr.collection.id == _collectionId)
        .firstOrNull;
    final folders = collectAllFolders(tree);

    return StudioModal(
      title: 'Save request',
      width: 440,
      onClose: () => varta.closeNewReqSaveModal(),
      actions: [
        StudioButton(
          label: 'Cancel',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: () => varta.closeNewReqSaveModal(),
        ),
        const SizedBox(width: 8),
        StudioButton(
          label: 'Save',
          kind: StudioButtonKind.primary,
          compact: true,
          busy: _busy,
          onPressed: _collectionId == null
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await varta.saveNewRequestTo(
                      collectionId: _collectionId!,
                      folderId: _folderId,
                      name: _name.text,
                    );
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('NAME', style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
          const SizedBox(height: 5),
          StudioField(
            controller: _name,
            hint: 'Request name',
            autofocus: true,
          ),
          const SizedBox(height: 14),
          Text('COLLECTION',
              style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in ws.collections)
                StudioChip(
                  label: c.name,
                  selected: c.id == _collectionId,
                  onTap: () => setState(() {
                    _collectionId = c.id;
                    _folderId = null;
                  }),
                ),
            ],
          ),
          if (folders.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('FOLDER (OPTIONAL)',
                style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StudioChip(
                  label: 'Root',
                  selected: _folderId == null,
                  onTap: () => setState(() => _folderId = null),
                ),
                for (final f in folders)
                  StudioChip(
                    label: f.name,
                    selected: f.id == _folderId,
                    onTap: () => setState(() => _folderId = f.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
