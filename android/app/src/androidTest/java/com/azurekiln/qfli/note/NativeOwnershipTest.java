package com.azurekiln.qfli.note;

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.os.Build;
import android.os.Bundle;
import android.os.SystemClock;
import android.system.Os;
import android.system.OsConstants;
import android.test.InstrumentationTestCase;
import android.test.InstrumentationTestRunner;
import android.util.JsonReader;
import android.util.JsonToken;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.StringReader;
import java.nio.ByteBuffer;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.concurrent.TimeUnit;

/** Installed Note-UID mechanism probe only; never a renderer or product transport. */
@SuppressWarnings("deprecation")
public final class NativeOwnershipTest extends InstrumentationTestCase {
    private static final String TARGET_PACKAGE = "com.azurekiln.qfli.note";
    private static final String PROBE_NAME = "libqfli_note_ownership_probe.so";
    private static final long RUN_TIMEOUT_MS = 45000;
    private static final int STDOUT_LIMIT = 64 * 1024;
    private static final int STDERR_LIMIT = 16 * 1024;
    private static final String[] NATIVE_BOOLEANS = {
        "subreaperVerified", "childCensusVerified", "wnowaitVerified",
        "termToKillVerified", "escapedDescendantReaped", "rootExitHeldWriterObserved",
        "nativeStdoutEof", "nativeStderrEof", "noChildren", "success"
    };

    public void testNativeOwnership() throws Exception {
        assertTrue("Built-in instrumentation runner required",
                getInstrumentation() instanceof InstrumentationTestRunner);
        Context target = getInstrumentation().getTargetContext();
        assertEquals("Unexpected target package", TARGET_PACKAGE, target.getPackageName());
        ApplicationInfo application = target.getApplicationInfo();
        int targetUid = android.os.Process.myUid();
        assertTrue("Root/shell execution is not installed Note-UID evidence",
                targetUid > 0 && targetUid != 2000);
        assertEquals("Instrumentation must run under the installed target UID",
                application.uid, targetUid);
        assertTrue("This probe is debug-only",
                (application.flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0);
        assertTrue("API 29 or newer is required", Build.VERSION.SDK_INT >= 29);
        assertTrue("A 64-bit target process is required", android.os.Process.is64Bit());
        String abi = Os.uname().machine;
        assertEquals("This first slice executes x86_64 only", "x86_64", abi);

        Bundle arguments = ((InstrumentationTestRunner) getInstrumentation()).getArguments();
        String expected = arguments == null ? null : arguments.getString("expected_probe_sha256");
        assertTrue("expected_probe_sha256 must be a lowercase SHA-256",
                expected != null && expected.matches("[0-9a-f]{64}"));
        assertNotNull("Installed nativeLibraryDir is missing", application.nativeLibraryDir);
        File nativeDirectory = new File(application.nativeLibraryDir).getCanonicalFile();
        File installed = new File(nativeDirectory, PROBE_NAME);
        assertEquals("The installed probe must not be a symlink", installed, installed.getCanonicalFile());
        assertTrue("Installed fixed probe is missing or not executable",
                installed.isFile() && installed.canExecute() && installed.length() > 0);
        assertTrue("Installed probe is unexpectedly large", installed.length() <= 16 * 1024 * 1024);
        String installedSha256 = sha256(installed);
        assertEquals("Installed bytes differ from the independently staged probe", expected, installedSha256);

        JSONObject nativeResult = runInstalledProbe(installed, target);
        assertEquals("Native schema must be integer 1", 1L, integer(nativeResult, "schema"));
        assertEquals("Wrong native scope", "note-uid-native-ownership", nativeResult.get("scope"));
        assertEquals("Native UID differs from target UID", (long) targetUid, integer(nativeResult, "uid"));
        long nativePid = integer(nativeResult, "pid");
        assertTrue("The proof must come from a separate native process",
                nativePid > 1 && nativePid != android.os.Process.myPid());
        long pageSize = Os.sysconf(OsConstants._SC_PAGESIZE);
        assertTrue("Only reviewed page sizes are accepted", pageSize == 4096 || pageSize == 16384);
        assertEquals("Native page size differs from the live target", pageSize, integer(nativeResult, "pageSize"));
        for (String field : NATIVE_BOOLEANS) {
            assertEquals("Native proof is missing/false/wrong-typed: " + field,
                    Boolean.TRUE, nativeResult.get(field));
        }
        assertTrue("Raw native observations object is required",
                nativeResult.get("observations") instanceof JSONObject);
        assertEquals("Installed probe changed during execution", installedSha256, sha256(installed));

        // Carry the entire native object. The hosted checker audits its raw observations.
        // Java never invents child/pipe cleanup proof or adds fields to the native result.
        JSONObject proof = new JSONObject();
        proof.put("schema", 1);
        proof.put("scope", "note-uid-native-ownership");
        proof.put("native", nativeResult);
        proof.put("targetPackage", TARGET_PACKAGE);
        proof.put("targetUid", targetUid);
        proof.put("installedPath", installed.getAbsolutePath());
        proof.put("installedSha256", installedSha256);
        proof.put("api", Build.VERSION.SDK_INT);
        proof.put("abi", abi);
        Bundle status = new Bundle();
        status.putString("qfliOwnershipProof", proof.toString());
        getInstrumentation().sendStatus(0, status);
    }

    private JSONObject runInstalledProbe(File installed, Context target) throws Exception {
        long deadline = SystemClock.elapsedRealtime() + RUN_TIMEOUT_MS;
        // No shell, copy, chmod, run-as, caller command, or caller path is accepted.
        java.lang.Process child = new ProcessBuilder(installed.getAbsolutePath())
                .directory(target.getFilesDir()).redirectErrorStream(false).start();
        BoundedDrain out = new BoundedDrain("ownership-stdout", child.getInputStream(), STDOUT_LIMIT);
        BoundedDrain err = new BoundedDrain("ownership-stderr", child.getErrorStream(), STDERR_LIMIT);
        boolean collected = false;
        out.start();
        err.start();
        try {
            child.getOutputStream().close();
            assertTrue("Native probe exceeded the finite deadline",
                    child.waitFor(remaining(deadline), TimeUnit.MILLISECONDS));
            out.join(remaining(deadline));
            err.join(remaining(deadline));
            assertFalse("Native stdout drain did not finish", out.isAlive());
            assertFalse("Native stderr drain did not finish", err.isAlive());
            assertTrue("Both Java drains must observe actual EOF", out.eof && err.eof);
            assertNull("Native stdout drain failed", out.error);
            assertNull("Native stderr drain failed", err.error);
            assertFalse("Native stdout exceeded its capture limit", out.overflow);
            assertFalse("Native stderr exceeded its capture limit", err.overflow);
            assertEquals("Native probe exited nonzero", 0, child.exitValue());
            assertEquals("Native probe emitted stderr", 0L, err.count());
            JSONObject result = parseNativeResult(out.bytes());
            collected = true;
            return result;
        } catch (Exception | AssertionError failure) {
            JSONObject diagnostic = new JSONObject();
            diagnostic.put("kind", "note-native-ownership-instrumentation-failure");
            diagnostic.put("failure", failure.toString());
            diagnostic.put("rootExitCode", child.isAlive() ? JSONObject.NULL : child.exitValue());
            diagnostic.put("stdout", out.diagnostic());
            diagnostic.put("stderr", err.diagnostic());
            Bundle status = new Bundle();
            status.putString("qfliOwnershipDiagnostic", diagnostic.toString());
            getInstrumentation().sendStatus(0, status);
            throw failure;
        } finally {
            if (!collected) {
                // Root containment only. A timeout/IO failure cannot establish native ownership cleanup.
                child.destroyForcibly();
                try {
                    child.waitFor(3, TimeUnit.SECONDS);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                }
                out.interrupt();
                err.interrupt();
                // Closing a pipe held by a descendant must not block instrumentation forever.
                Thread closer = new Thread(() -> {
                    closeQuietly(child.getInputStream());
                    closeQuietly(child.getErrorStream());
                }, "ownership-failed-pipe-close");
                closer.setDaemon(true);
                closer.start();
            }
        }
    }

    private static long remaining(long deadline) throws IOException {
        long left = deadline - SystemClock.elapsedRealtime();
        if (left <= 0) throw new IOException("Native ownership deadline expired");
        return left;
    }

    private static void closeQuietly(InputStream input) {
        try {
            input.close();
        } catch (IOException ignored) {
            // Failure is already fatal; closing a Java stream is not native EOF proof.
        }
    }

    private static String sha256(File file) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        try (InputStream input = new FileInputStream(file)) {
            byte[] block = new byte[8192];
            int count;
            while ((count = input.read(block)) != -1) digest.update(block, 0, count);
        }
        StringBuilder hex = new StringBuilder(64);
        for (byte value : digest.digest()) {
            hex.append(Character.forDigit((value & 255) >>> 4, 16));
            hex.append(Character.forDigit(value & 15, 16));
        }
        return hex.toString();
    }

    private static JSONObject parseNativeResult(byte[] bytes) throws Exception {
        String text = StandardCharsets.UTF_8.newDecoder()
                .onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(bytes)).toString();
        if (text.length() < 3 || text.indexOf('\n') != text.length() - 1 || text.indexOf('\r') >= 0) {
            throw new IOException("Native stdout must be one UTF-8 JSON object plus LF");
        }
        try (JsonReader reader = new JsonReader(new StringReader(text))) {
            reader.setLenient(false);
            Object value = readJson(reader, 0, new int[] {4096});
            if (!(value instanceof JSONObject) || reader.peek() != JsonToken.END_DOCUMENT) {
                throw new IOException("Native output has a non-object root or trailing data");
            }
            return (JSONObject) value;
        }
    }

    private static Object readJson(JsonReader reader, int depth, int[] budget) throws Exception {
        if (depth > 16 || --budget[0] < 0) throw new IOException("Native JSON exceeds bounded structure");
        switch (reader.peek()) {
            case BEGIN_OBJECT:
                JSONObject object = new JSONObject();
                reader.beginObject();
                while (reader.hasNext()) {
                    String key = reader.nextName();
                    if (object.has(key)) throw new IOException("Duplicate native JSON key");
                    object.put(key, readJson(reader, depth + 1, budget));
                }
                reader.endObject();
                return object;
            case BEGIN_ARRAY:
                JSONArray array = new JSONArray();
                reader.beginArray();
                while (reader.hasNext()) array.put(readJson(reader, depth + 1, budget));
                reader.endArray();
                return array;
            case STRING:
                return reader.nextString();
            case BOOLEAN:
                return reader.nextBoolean();
            case NULL:
                reader.nextNull();
                return JSONObject.NULL;
            case NUMBER:
                String number = reader.nextString();
                if (number.matches("-?(?:0|[1-9][0-9]*)")) return Long.valueOf(number);
                double value = Double.parseDouble(number);
                if (Double.isInfinite(value) || Double.isNaN(value)) throw new IOException("Non-finite native JSON number");
                return value;
            default:
                throw new IOException("Unexpected native JSON token");
        }
    }

    private static long integer(JSONObject object, String field) throws Exception {
        Object value = object.get(field);
        if (!(value instanceof Long)) throw new IOException("Native integer field is missing/wrong-typed: " + field);
        return (Long) value;
    }

    private static final class BoundedDrain extends Thread {
        private final InputStream input;
        private final int limit;
        private final ByteArrayOutputStream captured = new ByteArrayOutputStream();
        private long observed;
        volatile boolean eof;
        volatile boolean overflow;
        volatile IOException error;

        BoundedDrain(String name, InputStream input, int limit) {
            super(name);
            this.input = input;
            this.limit = limit;
            setDaemon(true);
        }

        @Override public void run() {
            try (InputStream stream = input) {
                byte[] block = new byte[4096];
                int count;
                while ((count = stream.read(block)) != -1) {
                    synchronized (this) {
                        observed += count;
                        int stored = Math.min(count, Math.max(0, limit - captured.size()));
                        captured.write(block, 0, stored);
                        overflow |= observed > limit;
                    }
                }
                eof = true;
            } catch (IOException failure) {
                error = failure;
            }
        }

        synchronized long count() { return observed; }
        synchronized byte[] bytes() { return captured.toByteArray(); }

        synchronized JSONObject diagnostic() throws Exception {
            byte[] bytes = captured.toByteArray();
            int offset = Math.max(0, bytes.length - 4096);
            JSONObject result = new JSONObject();
            result.put("observedBytes", observed);
            result.put("capturedBytes", bytes.length);
            result.put("overflow", overflow);
            result.put("readEof", eof);
            result.put("readError", error == null ? JSONObject.NULL : error.toString());
            result.put("tailUtf8", new String(bytes, offset, bytes.length - offset, StandardCharsets.UTF_8));
            return result;
        }
    }
}
