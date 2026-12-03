import 'dart:io';

import '../src/backend_protocol.dart';

Future<void> main() async {
  try {
    final request = await readBackendRequest(stdin);
    final response = renderBackendResponse(request);
    stdout.add(response);
    await stdout.flush();
  } on Object {
    stderr.write(backendErrorLine);
    await stderr.flush();
    exitCode = 2;
  }
}
