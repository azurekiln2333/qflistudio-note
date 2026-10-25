package io.flutter.embedding.android;

/** Runtime-only base shim: avoids FlutterActivity's Android View static init.
 * MainActivity is compiled against the genuine Flutter embedding, not this shim.
 * The check deliberately exercises only the actual platform handler and MIME.
 */
public class FlutterActivity extends android.app.Activity {
  public void configureFlutterEngine(io.flutter.embedding.engine.FlutterEngine engine) {}
  public void cleanUpFlutterEngine(io.flutter.embedding.engine.FlutterEngine engine) {}
}
