import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The release key stays out of the repo (android/key.properties is gitignored).
// Without it a release build falls back to the debug key.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.kuhy.clock"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.kuhy.clock"
        minSdk = 31
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystoreProperties.getProperty("storeFile") != null) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

val logicTestRuntime: Configuration by configurations.creating

dependencies {
    testImplementation("junit:junit:4.13.2")
    logicTestRuntime("junit:junit:4.13.2")
    logicTestRuntime("org.jetbrains.kotlin:kotlin-stdlib:2.4.20")
}

// The alarm maths needs no Android. testDebugUnitTest does, and the free SDK's
// android.jar breaks the step that prepares it, so these tests run on plain Java.
tasks.register<Test>("logicTest") {
    dependsOn("compileDebugKotlin", "compileDebugUnitTestKotlin")
    val classes = layout.buildDirectory.dir("tmp/kotlin-classes")
    testClassesDirs = files(classes.map { it.dir("debugUnitTest") })
    classpath = files(classes.map { it.dir("debug") }, testClassesDirs, logicTestRuntime)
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
