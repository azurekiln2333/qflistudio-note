import org.gradle.api.initialization.resolve.RepositoriesMode

// Standalone Gradle root for the Note toolchain extension.
//
// Never add this root to ../../settings.gradle.kts. The product root reads
// android/local.properties, requires flutter.sdk, includes the Flutter Gradle
// plugin build and applies dev.flutter.flutter-plugin-loader. This extension
// must configure and build with no Flutter SDK and no product Gradle state, so
// it declares its own plugin management and includes only :app.
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
    plugins {
        // Pinned here, not inherited from the product root.
        id("com.android.application") version "9.3.1"
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "qfli-note-toolchain"
include(":app")
