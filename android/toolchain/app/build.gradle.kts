import com.android.build.api.dsl.ApplicationExtension
import java.io.File
import java.util.Properties
import org.gradle.kotlin.dsl.configure

plugins {
    id("com.android.application")
}

// ---------------------------------------------------------------------------
// Isolation: this module is only valid inside the standalone toolchain root.
// ---------------------------------------------------------------------------
check(rootProject.name == "qfli-note-toolchain") {
    "android/toolchain must build as its own root: " +
        "gradle --project-dir android/toolchain :app:<task>"
}
check(projectDir.parentFile == rootProject.projectDir) {
    "android/toolchain/app must be a direct child of the toolchain root, " +
        "never an included subproject of the Flutter product build"
}
// Reading product Gradle state would make the extension depend on the product
// build. Neither file exists for this root, and no code below reads them.
check(rootProject.file("gradle.properties").isFile) { "toolchain root is incomplete" }

// ---------------------------------------------------------------------------
// Pins. Every reviewed input comes from toolchain.properties, not from
// flutter.sdk, local.properties, or a sibling product project.
// ---------------------------------------------------------------------------
val pins = Properties().apply {
    val file = rootProject.file("toolchain.properties")
    check(file.isFile) { "android/toolchain/toolchain.properties is missing" }
    file.inputStream().use { load(it) }
}

fun pin(name: String): String =
    pins.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }
        ?: throw GradleException("android/toolchain/toolchain.properties is missing $name")

check(gradle.gradleVersion == pin("gradle")) {
    "Gradle ${gradle.gradleVersion} does not match the reviewed pin ${pin("gradle")}"
}

val extensionId = pin("extension-id")
val productId = pin("product-id")
val abis: List<String> = pin("abis").split(",").map { it.trim() }
val driverName = pin("driver")
val payloadRoot = layout.projectDirectory.dir(pin("payload-root"))
val targetSdkPin = pin("target-sdk")

// This module compiles no native code, so it declares no ndkVersion and needs no
// NDK install. The runtime is built from the pinned Dart DEPS; the NDK it used is
// recorded by that runtime's own receipt, not by this scaffold.

// The committed identity is a scaffold marker, not a release claim. Only a
// packaging task must state its version; manifest and configuration tasks such
// as :app:processReleaseMainManifest legitimately carry "Release" in the name.
val scaffoldVersion = pin("version")
check(scaffoldVersion == "0.0.0-scaffold") {
    "toolchain.properties version must stay the scaffold marker, not a release claim"
}
val versionNameValue = providers.gradleProperty("toolchainVersion").orNull?.trim()
    ?.takeIf { it.isNotEmpty() } ?: scaffoldVersion
val versionCodeValue = (
    providers.gradleProperty("toolchainVersionCode").orNull?.trim()?.takeIf { it.isNotEmpty() }
        ?: pin("version-code")
    ).toIntOrNull() ?: throw GradleException("version-code is not an integer")

check(extensionId == "$productId.toolchain") {
    "Extension ID $extensionId must be the product ID plus .toolchain"
}
check(abis == listOf("arm64-v8a", "x86_64")) {
    "The reviewed universal package declares arm64-v8a and x86_64, in that order"
}
check(versionCodeValue in 1..2_100_000_000) {
    "version-code must fit the Android versionCode range"
}
check(Regex("[0-9][A-Za-z0-9._-]{0,63}").matches(versionNameValue)) {
    "version must match the release version grammar"
}
check(Regex("lib[A-Za-z0-9][A-Za-z0-9+._-]{0,119}\\.so").matches(driverName)) {
    "driver must be a native library basename"
}
val releaseRequested = gradle.startParameter.taskNames.any { name ->
    name.contains("release", ignoreCase = true) &&
        listOf("assemble", "bundle", "install").any { name.contains(it, ignoreCase = true) }
}
if (releaseRequested) {
    check(versionNameValue != scaffoldVersion &&
        providers.gradleProperty("toolchainVersionCode").isPresent) {
        "A release package needs -PtoolchainVersion=<version> -PtoolchainVersionCode=<code>"
    }
}

// Optional external staging root. Absent, the payload is expected under the
// gitignored in-tree jniLibs directory. Either way the bytes are produced by
// the shared product runtime pipeline and are never generated here.
val stagedRootOverride = providers.gradleProperty("toolchainPayloadRoot").orNull?.trim()
val stagedRoot: File = if (stagedRootOverride.isNullOrEmpty()) {
    payloadRoot.asFile
} else {
    val override = File(stagedRootOverride)
    check(override.isAbsolute) { "-PtoolchainPayloadRoot must be an absolute path" }
    override
}

// ---------------------------------------------------------------------------
// Payload presence gate.
//
// Scope: this proves the two staged drivers exist, are non-empty, and start
// with an ELF header. That is a staging prerequisite ONLY. It is not an ELF
// gate: it does not prove PIE, ABI, ISA, 16 KiB alignment, dependency closure,
// or that both files come from the same runtime build. Those proofs belong to
// the hosted package gate that reads the built APK, and they stay impossible
// until a real runtime produces the payload.
// ---------------------------------------------------------------------------
val payloadFiles: Map<String, File> =
    abis.associateWith { abi -> File(stagedRoot, "$abi/$driverName") }

fun payloadProblems(): List<String> = payloadFiles.flatMap { (abi, file) ->
    when {
        !file.isFile -> listOf("missing $abi payload: ${file.path}")
        file.length() == 0L -> listOf("empty $abi payload: ${file.path}")
        else -> {
            val header = file.inputStream().use { it.readNBytes(4) }
            when {
                header.size < 4 -> listOf("truncated header in $abi payload: ${file.path}")
                !header.contentEquals(
                    byteArrayOf(0x7f, 'E'.code.toByte(), 'L'.code.toByte(), 'F'.code.toByte()),
                ) -> listOf("not an ELF image: $abi ${file.path}")
                else -> emptyList()
            }
        }
    }
}

// Registered before android {} so the task exists for configuration-time
// wiring; the file reads stay inside doLast, so configuration succeeds while
// the payload is intentionally absent.
val verifyToolchainPayloadStaged by tasks.registering {
    group = "verification"
    description =
        "Fail closed unless both staged ABI drivers exist (presence only, not an ELF gate)"
    doLast {
        val problems = payloadProblems()
        check(problems.isEmpty()) {
            "The Note toolchain payload is not available:\n" +
                problems.joinToString("\n") +
                "\nStage the product-shared $driverName for arm64-v8a and x86_64 first. " +
                "Do not substitute libapp.so, a placeholder ELF, or one ABI for two."
        }
    }
}

// ---------------------------------------------------------------------------
// Container definition.
// ---------------------------------------------------------------------------
extensions.configure<ApplicationExtension> {
    namespace = extensionId
    compileSdk = pin("compile-sdk").toInt()
    buildToolsVersion = pin("build-tools")

    defaultConfig {
        applicationId = extensionId
        minSdk = pin("min-sdk").toInt()
        targetSdk = targetSdkPin.toInt()
        versionCode = versionCodeValue
        versionName = versionNameValue

        // No capability is claimed yet. Core's catalog and Note's proven
        // renderer replace these two values before preview becomes available.
        manifestPlaceholders["toolchainProtocol"] = "qfli-toolchain/1"
        manifestPlaceholders["toolchainLanguage"] = "note"
        manifestPlaceholders["toolchainVersion"] = versionNameValue
        manifestPlaceholders["toolchainActions"] = "[]"
        manifestPlaceholders["toolchainCommands"] = "{}"
        manifestPlaceholders["toolchainAssetsVersion"] = versionNameValue
        manifestPlaceholders["toolchainManifestPath"] = "qfli-toolchain/manifest.json"
    }

    sourceSets.getByName("main").jniLibs.setSrcDirs(listOf(stagedRoot))

    // One universal APK. No splits block and no abiFilters: ABI splitting is
    // off by default, and the staged jniLibs tree itself must contain both
    // reviewed ABIs, which the payload gate enforces per ABI.
    buildFeatures {
        buildConfig = false
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    packaging {
        jniLibs {
            // Legacy packaging keeps jniLibs extracted at install time, which
            // the contract's extraction and hashing model requires.
            useLegacyPackaging = true
            // Payload bytes are final producer output; never strip or rewrite.
            keepDebugSymbols.add("**/*.so")
        }
    }

    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            isShrinkResources = false
            // No signing key exists in this repository. Output stays unsigned
            // here; central signing happens in the private release repository.
            signingConfig = null
        }
    }
}

// ---------------------------------------------------------------------------
// Wiring.
//
// The gate hangs only on paths that would write payload bytes into a package:
// merge*NativeLibs* plus the assemble, bundle and install families.
//
// `package*` is deliberately NOT matched as a family. AGP also has resource-only
// package tasks such as packageReleaseResources, which sit near the manifest
// pipeline; a blanket prefix match would block :app:processReleaseMainManifest
// and make the manifest proof impossible without a runtime. Nothing is lost:
// every real package task is reached through assemble/bundle/install, and its
// payload enters through merge*NativeLibs*, which is gated here.
// ---------------------------------------------------------------------------
val packagingFamilies = listOf("assemble", "bundle", "install")

tasks.matching { task ->
    val name = task.name
    (name.startsWith("merge") && name.contains("NativeLibs")) ||
        packagingFamilies.any { name.startsWith(it) }
}.configureEach {
    dependsOn(verifyToolchainPayloadStaged)
}
