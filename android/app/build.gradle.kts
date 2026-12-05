plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.azurekiln.qfli.note"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.azurekiln.qfli.note"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "android.test.InstrumentationTestRunner"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// Opt in only for the hosted ownership slice; ordinary debug and release keep their defaults.
val nativeOwnershipProbe = providers.gradleProperty("noteNativeOwnershipProbe")
    .map { it.toBooleanStrict() }.getOrElse(false)

// AGP 9.3 JniLibsApkPackaging uses Property<Boolean>; keepDebugSymbols is a SetProperty.
androidComponents {
    onVariants(selector().withBuildType("debug")) { variant ->
        variant.androidTest?.packaging?.jniLibs?.excludes?.add("**/libqfli_note_ownership_probe.so")
        if (nativeOwnershipProbe) {
            variant.packaging.jniLibs.useLegacyPackaging.set(true)
            variant.packaging.jniLibs.keepDebugSymbols.add("**/libqfli_note_ownership_probe.so")
        } else {
            variant.packaging.jniLibs.excludes.add("**/libqfli_note_ownership_probe.so")
        }
    }
}

// JUnit3 android.test classes are platform optional libraries, not new Maven dependencies.
val ownershipTestPlatform = androidComponents.sdkComponents.sdkDirectory.map {
    it.dir("platforms/android-${android.compileSdk}")
}
dependencies {
    add("androidTestCompileOnly", files(
        ownershipTestPlatform.map { it.file("optional/android.test.runner.jar") },
        ownershipTestPlatform.map { it.file("optional/android.test.base.jar") },
    ))
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.fromTarget("17")
    }
}

flutter {
    source = "../.."
}
