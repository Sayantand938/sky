import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing identity lives OUTSIDE the repo in
// ~/android-signing-keys/sky/ (keystore + passwords, never committed).
// storeFile in signing.properties is resolved RELATIVE to that folder,
// so the folder is portable across machines. If absent, the release
// build simply stays unsigned.
val skySigningDir = File(System.getProperty("user.home"), "android-signing-keys/sky")
val skySigning = Properties()
val skySigningFile = File(skySigningDir, "signing.properties")
if (skySigningFile.exists()) {
    skySigningFile.inputStream().use { skySigning.load(it) }
}

android {
    namespace = "com.sayantan.sky"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.sayantan.sky"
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
        create("release") {
            if (skySigningFile.exists()) {
                storeFile = File(skySigningDir, skySigning.getProperty("storeFile"))
                storePassword = skySigning.getProperty("storePassword")
                keyAlias = skySigning.getProperty("keyAlias")
                keyPassword = skySigning.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Signs with ~/android-signing-keys/sky/sky-release.jks when
            // present, otherwise emits an unsigned APK.
            if (skySigningFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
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
