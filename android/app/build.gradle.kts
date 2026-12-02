plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadStoreFile = System.getenv("NOVAFY_UPLOAD_STORE_FILE")
val uploadStorePassword = System.getenv("NOVAFY_UPLOAD_STORE_PASSWORD")
val uploadKeyAlias = System.getenv("NOVAFY_UPLOAD_KEY_ALIAS")
val uploadKeyPassword = System.getenv("NOVAFY_UPLOAD_KEY_PASSWORD")
val uploadSigningValues = listOf(
    uploadStoreFile,
    uploadStorePassword,
    uploadKeyAlias,
    uploadKeyPassword,
)
val releaseSigningConfigured = uploadSigningValues.all { !it.isNullOrBlank() }

if (uploadSigningValues.any { !it.isNullOrBlank() } && !releaseSigningConfigured) {
    throw GradleException(
        "Set all NOVAFY_UPLOAD_STORE_FILE, NOVAFY_UPLOAD_STORE_PASSWORD, " +
            "NOVAFY_UPLOAD_KEY_ALIAS, and NOVAFY_UPLOAD_KEY_PASSWORD values.",
    )
}

if (!releaseSigningConfigured) {
    logger.warn(
        "Release APK is using the debug signing key. Configure NOVAFY_UPLOAD_* " +
            "environment variables before publishing.",
    )
}

android {
    namespace = "com.example.novafy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.novafy"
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
        if (releaseSigningConfigured) {
            create("release") {
                storeFile = file(checkNotNull(uploadStoreFile))
                storePassword = checkNotNull(uploadStorePassword)
                keyAlias = checkNotNull(uploadKeyAlias)
                keyPassword = checkNotNull(uploadKeyPassword)
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (releaseSigningConfigured) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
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
