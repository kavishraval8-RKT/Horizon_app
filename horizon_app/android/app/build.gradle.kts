import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key lives in android/key.properties + the .jks it points to.
// Both are gitignored: back them up, or you can never ship an update again.
val keyProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val releaseStore = keyProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }?.let { file(it) }
val missingSigningSettings = listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
    .filter { keyProperties.getProperty(it).isNullOrBlank() }
val validateHorizonReleaseSigning = tasks.register("validateHorizonReleaseSigning") {
    doLast {
        check(missingSigningSettings.isEmpty()) {
            "Release signing requires android/key.properties with: ${missingSigningSettings.joinToString()}."
        }
        check(releaseStore?.isFile == true) {
            "The release keystore configured in android/key.properties could not be found."
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateHorizonReleaseSigning)
}

android {
    namespace = "com.example.horizon_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent: changing this makes Android treat it as a different app.
        applicationId = "me.streamharbor.horizon"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

    }

    if (providers.environmentVariable("HORIZON_ANDROID_ARM64_ONLY").orNull == "true") {
        // Some AndroidX dependencies ship JNI libraries for all ABIs even
        // when Flutter builds its application and engine for ARM64 only.
        packaging.jniLibs.excludes.addAll(
            listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
        )
    }

    signingConfigs {
        create("release") {
            keyAlias = keyProperties["keyAlias"] as String?
            keyPassword = keyProperties["keyPassword"] as String?
            storeFile = releaseStore
            storePassword = keyProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
