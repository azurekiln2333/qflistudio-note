/// Build this entrypoint as a separate audit HAP. Production main is unchanged.
library;

import 'package:flutter/widgets.dart';
import 'package:qfli_note/audit/note_device_audit_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NoteDeviceAuditApp());
}
