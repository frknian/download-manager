import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Opsiyonel kalıcı release imzalama: CI env değişkenlerinden veya yerel
// app/android/key.properties dosyasından okunur; gizli anahtarlar repoya girmez.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}
val releaseStorePath: String? =
    System.getenv("ANDROID_KEYSTORE_PATH") ?: keystoreProperties.getProperty("storeFile")
val releaseStorePassword: String? =
    System.getenv("ANDROID_KEYSTORE_PASSWORD") ?: keystoreProperties.getProperty("storePassword")
val releaseKeyAlias: String? =
    System.getenv("ANDROID_KEY_ALIAS") ?: keystoreProperties.getProperty("keyAlias")
val releaseKeyPassword: String? =
    System.getenv("ANDROID_KEY_PASSWORD") ?: keystoreProperties.getProperty("keyPassword")
val hasReleaseSigning: Boolean =
    !releaseStorePath.isNullOrBlank() &&
        !releaseStorePassword.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPassword.isNullOrBlank() &&
        file(releaseStorePath).exists()

android {
    namespace = "dev.dmapp.download_manager"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.dmapp.download_manager"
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

    // youtubedl-android, Python ve ffmpeg'i .so olarak getirir ve diskten çalıştırır;
    // sıkıştırılmış ve açılmamış yerel kitaplıklarla bulunamazlar.
    packaging {
        jniLibs.useLegacyPackaging = true
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Kalıcı release keystore yapılandırıldıysa onu kullan; yoksa
            // yalnızca test/sideload derlemeleri için debug anahtarına düş.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
    // FileProvider: indirilen dosyayı paylaşma ve başka uygulamada açma.
    implementation("androidx.core:core:1.13.1")
    // GPL-3.0: yt-dlp, Python ve ffmpeg'i Android'e getirir (bkz. DECISIONS.md).
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
    // Transitive CVE patches flagged by OSV-Scanner v2.8.1 (see SECURITY_AUDIT.md).
    implementation(platform("com.fasterxml.jackson:jackson-bom:2.23.1"))
    constraints {
        implementation("org.apache.commons:commons-compress:1.28.0") {
            because("Patch 7 OSV vulnerabilities in transitive commons-compress 1.12")
        }
        implementation("commons-io:commons-io:2.22.0") {
            because("Patch 2 OSV vulnerabilities in transitive commons-io 2.5")
        }
        implementation("com.fasterxml.jackson.core:jackson-core:2.23.1") {
            because("Patch 4 OSV vulnerabilities in transitive jackson-core 2.11.1")
        }
        implementation("com.fasterxml.jackson.core:jackson-databind:2.23.1") {
            because("Patch 15 OSV vulnerabilities in transitive jackson-databind 2.11.1")
        }
        implementation("com.google.guava:guava:33.8.0-android") {
            because("Patch GHSA-xxph-c9ww-hj94 in transitive guava 33.3.1-android")
        }
    }
}
