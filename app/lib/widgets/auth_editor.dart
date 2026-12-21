import '../bridge/models.dart';
import '../ui/studio_ui.dart';

/// Shared auth editor used by the REST, GraphQL and gRPC request panels.
class AuthEditor extends StatelessWidget {
  final AuthConfig auth;
  final ValueChanged<AuthConfig> onChanged;

  const AuthEditor({super.key, required this.auth, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          children: [
            for (final (type, label) in [
              (AuthType.none, 'None'),
              (AuthType.basic, 'Basic'),
              (AuthType.bearer, 'Bearer'),
              (AuthType.apiKey, 'API Key'),
            ])
              StudioChip(
                label: label,
                selected: auth.authType == type,
                onTap: () => onChanged(AuthConfig(
                  authType: type,
                  basic: auth.basic,
                  bearer: auth.bearer,
                  apiKey: auth.apiKey,
                )),
              ),
          ],
        ),
        const SizedBox(height: 14),
        switch (auth.authType) {
          AuthType.none => Text(
              'This request sends no authentication.',
              style: TextStyle(color: t.textMuted, fontSize: 12),
            ),
          AuthType.basic => _BasicEditor(
              value: auth.basic ?? const BasicAuth(username: '', password: ''),
              onChanged: (b) => onChanged(AuthConfig(
                authType: auth.authType,
                basic: b,
                bearer: auth.bearer,
                apiKey: auth.apiKey,
              )),
            ),
          AuthType.bearer => _BearerEditor(
              value: auth.bearer ?? const BearerAuth(token: ''),
              onChanged: (b) => onChanged(AuthConfig(
                authType: auth.authType,
                basic: auth.basic,
                bearer: b,
                apiKey: auth.apiKey,
              )),
            ),
          AuthType.apiKey => _ApiKeyEditor(
              value: auth.apiKey ??
                  const ApiKeyAuth(
                      key: '', value: '', addTo: ApiKeyTarget.header),
              onChanged: (k) => onChanged(AuthConfig(
                authType: auth.authType,
                basic: auth.basic,
                bearer: auth.bearer,
                apiKey: k,
              )),
            ),
        },
      ],
    );
  }
}

class _FieldRow extends StatefulWidget {
  final String label;
  final String initial;
  final String hint;
  final bool obscure;
  final ValueChanged<String> onChanged;

  const _FieldRow({
    required this.label,
    required this.initial,
    required this.hint,
    required this.onChanged,
    this.obscure = false,
  });

  @override
  State<_FieldRow> createState() => _FieldRowState();
}

class _FieldRowState extends State<_FieldRow> {
  late final TextEditingController _c =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label,
              style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
          const SizedBox(height: 5),
          StudioField(
            controller: _c,
            hint: widget.hint,
            mono: true,
            dense: true,
            obscure: widget.obscure,
            onChanged: widget.onChanged,
          ),
        ],
      ),
    );
  }
}

class _BasicEditor extends StatelessWidget {
  final BasicAuth value;
  final ValueChanged<BasicAuth> onChanged;
  const _BasicEditor({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _FieldRow(
          label: 'USERNAME',
          initial: value.username,
          hint: 'username',
          onChanged: (v) =>
              onChanged(BasicAuth(username: v, password: value.password)),
        ),
        _FieldRow(
          label: 'PASSWORD',
          initial: value.password,
          hint: 'password',
          obscure: true,
          onChanged: (v) =>
              onChanged(BasicAuth(username: value.username, password: v)),
        ),
      ],
    );
  }
}

class _BearerEditor extends StatelessWidget {
  final BearerAuth value;
  final ValueChanged<BearerAuth> onChanged;
  const _BearerEditor({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return _FieldRow(
      label: 'TOKEN',
      initial: value.token,
      hint: 'token or {{token}}',
      onChanged: (v) => onChanged(BearerAuth(token: v)),
    );
  }
}

class _ApiKeyEditor extends StatelessWidget {
  final ApiKeyAuth value;
  final ValueChanged<ApiKeyAuth> onChanged;
  const _ApiKeyEditor({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldRow(
          label: 'KEY',
          initial: value.key,
          hint: 'X-API-Key',
          onChanged: (v) => onChanged(ApiKeyAuth(
              key: v, value: value.value, addTo: value.addTo)),
        ),
        _FieldRow(
          label: 'VALUE',
          initial: value.value,
          hint: 'secret or {{api_key}}',
          onChanged: (v) => onChanged(ApiKeyAuth(
              key: value.key, value: v, addTo: value.addTo)),
        ),
        Text('ADD TO', style: context.studio.sectionLabelStyle.copyWith(fontSize: 9.5)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            StudioChip(
              label: 'Header',
              selected: value.addTo == ApiKeyTarget.header,
              onTap: () => onChanged(ApiKeyAuth(
                  key: value.key,
                  value: value.value,
                  addTo: ApiKeyTarget.header)),
            ),
            StudioChip(
              label: 'Query param',
              selected: value.addTo == ApiKeyTarget.query,
              onTap: () => onChanged(ApiKeyAuth(
                  key: value.key,
                  value: value.value,
                  addTo: ApiKeyTarget.query)),
            ),
          ],
        ),
      ],
    );
  }
}
