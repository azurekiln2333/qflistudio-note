// Root of the standalone Note toolchain build.
//
// All container rules live in app/build.gradle.kts. This file only proves the
// root really is Flutter-free: if a shared configuration had applied the Flutter
// plugin, the extension payload would depend on the product toolchain, which the
// container contract forbids.
tasks.register("verifyToolchainRoot") {
    group = "verification"
    description = "Prove the toolchain root does not expose the Flutter Gradle plugin."
    doLast {
        val flutterPlugin = runCatching {
            Class.forName("dev.flutter.fluttergradle.FlutterPlugin")
        }
        check(flutterPlugin.isFailure) {
            "the toolchain root must not have the Flutter Gradle plugin on its classpath"
        }
        check(gradle.includedBuilds.isEmpty()) {
            "the toolchain root must not include a composite Flutter build"
        }
    }
}
