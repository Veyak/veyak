// Thin barrel re-exporting all generated domain models and DTOs so app code
// can import `package:veyak/bridge/models.dart` cleanly across codegen runs.

export 'lib.dart';
export 'third_party/veyak_models.dart';
export 'api/dto.dart';
export 'api/events.dart' show CoreEventDto;
export 'api/deep_link.dart' show ThemeDeepLinkDto;
