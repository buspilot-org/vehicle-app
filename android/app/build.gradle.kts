import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Push (README, "Messages"): on when the build has the Firebase
// config of this app. Without the file the app builds and runs without push.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Release signing with the Play upload key (see README, "Release (Android)").
// Values come from environment variables first, then from the git-ignored
// android/key.properties. Without a keystore, release builds are signed with
// the debug key, so contributors' builds keep working (Play rejects those).
// The checks below run only for release tasks, so debug builds never fail
// over release signing.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun signingValue(env: String, property: String): String? =
    System.getenv(env)?.takeIf { it.isNotBlank() }
        ?: keyProperties.getProperty(property)?.takeIf { it.isNotBlank() }

// Relative paths resolve from android/, where key.properties lives; a leading
// "~/" means the home directory.
val uploadStoreFile = signingValue("BUSPILOT_UPLOAD_STORE_FILE", "storeFile")?.let {
    if (it.startsWith("~/")) File(System.getProperty("user.home"), it.substring(2))
    else rootProject.file(it)
}
val uploadStorePassword = signingValue("BUSPILOT_UPLOAD_STORE_PASSWORD", "storePassword")
val uploadKeyAlias = signingValue("BUSPILOT_UPLOAD_KEY_ALIAS", "keyAlias") ?: "upload"
// PKCS12 keystores (keytool's default) have one password for store and key.
val uploadKeyPassword = signingValue("BUSPILOT_UPLOAD_KEY_PASSWORD", "keyPassword") ?: uploadStorePassword
val hasUploadKey = uploadStoreFile != null && uploadStorePassword != null
val isReleaseBuild = gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }

if (isReleaseBuild) {
    if ((uploadStoreFile == null) != (uploadStorePassword == null)) {
        throw GradleException(
            "Upload key half configured: " +
                (if (uploadStoreFile == null) "keystore path" else "keystore password") +
                " missing (android/key.properties or BUSPILOT_UPLOAD_*; build with tool/build_android_release.sh).",
        )
    }
    if (uploadStoreFile != null && !uploadStoreFile.exists()) {
        throw GradleException("Upload keystore not found: $uploadStoreFile")
    }
    if (!hasUploadKey) {
        logger.warn("No upload key configured: the release build is signed with the debug key and cannot be uploaded to Play.")
    }
}

android {
    namespace = "org.buspilot.vehicle"
    // 37 instead of flutter.compileSdkVersion (36): permission_handler_android 14.x needs it.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The Play package name. It can never change after the first upload to
        // Google Play (decided in #16). The dedicated-phone docs use it too.
        applicationId = "org.buspilot.vehicle"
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
        if (hasUploadKey) {
            create("upload") {
                storeFile = uploadStoreFile
                storePassword = uploadStorePassword
                keyAlias = uploadKeyAlias
                keyPassword = uploadKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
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

dependencies {
    // Android Auto (vehicle-app#255).
    implementation("androidx.car.app:app:1.7.0")
    implementation("androidx.car.app:app-projected:1.7.0")
    // The car's map uses the library of the phone's map (maplibre_gl): the
    // same version, so that the app holds it once.
    implementation("org.maplibre.gl:android-sdk-opengl:13.7.1")
    testImplementation("junit:junit:4.13.2")
}
