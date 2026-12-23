import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Where the signing keys are, and their passwords. Git ignores this file, and the keys lie outside the repo.
// One set of entries per app: beta.storeFile, beta.storePassword, beta.keyAlias and beta.keyPassword, and
// the same with "store" from phase 5 on. See docs/HOSTED_TEST_SETUP.md.
val signing = Properties()
rootProject.file("key.properties").let { file ->
    if (file.isFile) file.reader().use { signing.load(it) }
}

android {
    namespace = "com.fairnex.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent after the first store upload.
        applicationId = "com.fairnex.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        for (app in listOf("beta", "store")) {
            create(app) {
                storeFile = signing.getProperty("$app.storeFile")?.let { file(it) }
                storePassword = signing.getProperty("$app.storePassword")
                keyAlias = signing.getProperty("$app.keyAlias")
                keyPassword = signing.getProperty("$app.keyPassword")
            }
        }
    }

    // Two apps from the same code. Every Android command names one of them, for example `--flavor store`.
    // The build type "release" has no signing key of its own: it would win over the one named here.
    flavorDimensions += "channel"
    productFlavors {
        create("store") {
            dimension = "channel"
            manifestPlaceholders["appName"] = "FairNex"
            // The debug key until phase 5 sets up signing, so `flutter run --release` works.
            signingConfig =
                signingConfigs.getByName(if (signing.containsKey("store.storeFile")) "store" else "debug")
        }
        // The test version: an app of its own, next to the one from the store.
        create("beta") {
            dimension = "channel"
            applicationIdSuffix = ".beta"
            manifestPlaceholders["appName"] = "FairNex Beta"
            signingConfig = signingConfigs.getByName("beta")
        }
    }
}

androidComponents {
    // The beta exists only as a release build. A debug build has another signature: `flutter run` would
    // remove the real beta from that phone, with everything it had not sent yet.
    beforeVariants(selector().withFlavor("channel" to "beta")) { it.enable = it.buildType == "release" }
}

// Without this, a beta build without its key would end with an error that does not say what to do.
val checkBetaKey by tasks.registering {
    val missing =
        listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
            .map { "beta.$it" }
            .filter { signing.getProperty(it).isNullOrBlank() }
    doLast {
        if (missing.isNotEmpty()) {
            throw GradleException(
                "FairNex Beta cannot be signed. Missing in apps/user_app/android/key.properties: " +
                    "${missing.joinToString()}. See docs/HOSTED_TEST_SETUP.md."
            )
        }
    }
}
tasks.configureEach { if (name == "preBetaReleaseBuild") dependsOn(checkBetaKey) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
