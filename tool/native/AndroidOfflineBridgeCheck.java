import com.azurekiln.qfli.note.MainActivity;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.Map;
import sun.misc.Unsafe;

/** Executes the actual compiled private handler; no Android app/device claim. */
public final class AndroidOfflineBridgeCheck {
  private static final class Reply implements MethodChannel.Result {
    String code;
    String message;
    int replies;
    boolean unsupported;
    public void success(Object value) { replies++; }
    public void error(String code, String message, Object details) {
      this.code = code;
      this.message = message;
      replies++;
    }
    public void notImplemented() { unsupported = true; replies++; }
  }

  public static void main(String[] args) throws Exception {
    Field field = Unsafe.class.getDeclaredField("theUnsafe");
    field.setAccessible(true);
    // Skip Android Activity/Looper construction. Only the production handler
    // under test runs; touching Android APIs would fail on the SDK stub jar.
    MainActivity activity = (MainActivity) ((Unsafe) field.get(null)).allocateInstance(MainActivity.class);
    Method handler = MainActivity.class.getDeclaredMethod("onPlatformCall", MethodCall.class, MethodChannel.Result.class);
    handler.setAccessible(true);
    int assertions = 0;
    Object[] urls = {null, "", "https://example.com", "http://example.com", "//example.com", "file:///local.md", "javascript:alert(1)", "obsidian://vault/note", 42};
    for (String method : new String[] {"openUrl", "openAgreement"}) {
      for (Object url : urls) {
        Map<String, Object> values = new HashMap<>();
        values.put("url", url);
        Reply reply = new Reply();
        handler.invoke(activity, new MethodCall(method, values), reply);
        if (reply.replies != 1 || !"OFFLINE_ONLY".equals(reply.code) || reply.message == null || reply.message.isEmpty()) {
          throw new AssertionError(method + " must refuse before parsing URL/launching Activity; got " + reply.code);
        }
        assertions++;
      }
      // MethodCall.argument throws for a non-map payload. This must not read it.
      Reply poisoned = new Reply();
      handler.invoke(activity, new MethodCall(method, new Object()), poisoned);
      if (poisoned.replies != 1 || !"OFFLINE_ONLY".equals(poisoned.code) || poisoned.message == null || poisoned.message.isEmpty()) {
        throw new AssertionError("Malformed arguments must be refused exactly once before processing");
      }
      assertions++;
    }
    Reply unknown = new Reply();
    handler.invoke(activity, new MethodCall("unknown", null), unknown);
    if (!unknown.unsupported || unknown.replies != 1) throw new AssertionError("Unknown method contract changed");
    assertions++;
    Method mime = MainActivity.class.getDeclaredMethod("mimeFor", String.class);
    mime.setAccessible(true);
    if (!"text/markdown".equals(mime.invoke(activity, "local.MD"))) throw new AssertionError("Local Markdown MIME changed");
    if (!"application/octet-stream".equals(mime.invoke(activity, "local.bin"))) throw new AssertionError("Local fallback MIME changed");
    assertions += 2;
    System.out.println("PASS actual compiled Android handler: " + assertions + " assertions; OFFLINE_ONLY before argument parsing/system actions. Android device/local picker IO remain unverified.");
  }
}
