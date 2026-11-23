plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ===== J-1: FIREBASE CRASHLYTICS =====
// The Firebase plugins join the build only when the project's
// google-services.json is in place (docs/firebase-setup.md). Without it every
// build still works and the game simply runs without crash reports.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

// ===== E-13: STORE BUILD =====
// WIGGLE_PLAY_STORE=true marks the Google Play build (CI's bundle job): it
// needs your AdMob app id in WIGGLE_ADMOB_APP_ID and refuses to build without
// it, so a store build can never ship Google's test ids.
val playStore = System.getenv("WIGGLE_PLAY_STORE") == "true"
val storeAdmobAppId: String? = System.getenv("WIGGLE_ADMOB_APP_ID")?.takeIf { it.isNotBlank() }
if (playStore && storeAdmobAppId == null) {
    throw GradleException("WIGGLE_PLAY_STORE=true needs WIGGLE_ADMOB_APP_ID (your AdMob app id, ca-app-pub-…~…)")
}

android {
    namespace = "com.wiggle.loop"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Same id as the v1 web build, so this installs as an update on test phones.
        applicationId = "com.wiggle.loop"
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
        // E-13: Google's TEST AdMob app id unless this is the store build
        manifestPlaceholders["admobAppId"] = if (playStore) storeAdmobAppId!! else "ca-app-pub-3940256099942544~3347511713"
    }

    // E-13: the store build (WIGGLE_PLAY_STORE=true) drops the Firebase Test Lab
    // game-loop hooks from its manifest (src/playStore/AndroidManifest.xml);
    // beta APKs keep them so Test Lab can still play them
    if (playStore) {
        sourceSets.getByName("release").manifest.srcFile("src/playStore/AndroidManifest.xml")
    }

    // Two keys:
    //  - debug.keystore: stable, non-secret TEST key (same as the v1 APK) so
    //    sideloaded builds always install over each other;
    //  - the Play upload key, only when WIGGLE_UPLOAD_STORE_FILE (+ password,
    //    alias, key password) are set — CI gets them from repository secrets
    //    (docs/store-checklist.md). Never commit the upload key.
    val uploadStore = System.getenv("WIGGLE_UPLOAD_STORE_FILE")
    signingConfigs {
        getByName("debug") {
            storeFile = file("debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        if (uploadStore != null && file(uploadStore).exists()) {
            create("upload") {
                storeFile = file(uploadStore)
                storePassword = System.getenv("WIGGLE_UPLOAD_STORE_PASSWORD")
                keyAlias = System.getenv("WIGGLE_UPLOAD_KEY_ALIAS")
                keyPassword = System.getenv("WIGGLE_UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("debug")
        }
        release {
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
            // R8 stays on; keep WorkManager's reflective Room database (ads SDK)
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
