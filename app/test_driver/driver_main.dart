/// Driver-enabled entrypoint for automated UI driving (screen recordings,
/// e2e probes). Not used by production builds.
library;

import 'package:flutter_driver/driver_extension.dart';

import 'package:veyak/main.dart' as app;

void main() {
  enableFlutterDriverExtension();
  app.main(const []);
}
