import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key, kept out of the repo. CI writes key.properties from
// repository secrets; locally the file is absent and the build falls back to
// the debug key so `flutter run --release` still works. Every release APK is
// signed with the one shared key, so updates install over each other instead
// of forcing an uninstall.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.kuhy.phone"
    // The same for every app of the suite.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.kuhy.phone"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 12: the call notification style and the call API it uses.
        minSdk = 31
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Only declared when key.properties exists; otherwise the release
        // build falls back to the debug key below.
        if (keystoreProperties.getProperty("storeFile") != null) {
            create("release") {
                // Absolute path: key.properties is read from android/, but
                // Gradle's file() resolves against android/app/.
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
        }
    }

    // The relay brings its library for every processor, 10 MB each: only the wanted one is packed.
    val wanted = findProperty("target-platform")?.toString() ?: "android-arm64,android-x64"
    if ("android-x64" !in wanted) packaging.jniLibs.excludes += "lib/x86_64/libgojni.so"
    if ("android-arm64" !in wanted) packaging.jniLibs.excludes += "lib/arm64-v8a/libgojni.so"
}

// Sends through Google Messages; written in Go, see phone/relay.
val relay = layout.projectDirectory.file("libs/relay.aar")
val buildRelay = tasks.register<Exec>("buildRelay") {
    val source = rootProject.file("../relay")
    inputs.files(fileTree(source) { include("*.go", "go.mod", "go.sum", "build.sh") })
    outputs.file(relay)
    commandLine(source.resolve("build.sh").path, relay.asFile.path)
}

dependencies {
    implementation(files(relay).builtBy(buildRelay))
    // Reads and writes MMS messages. Its own way of sending, which needs okhttp, is not used.
    implementation("com.klinkerapps:android-smsmms:5.2.6") {
        exclude(group = "com.squareup.okhttp")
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

// The Dart compile runs beside Kotlin, R8 and packaging: 10-15 s off a release build.
apply(from = rootProject.file("../../tool/flutter_worker.gradle"))
