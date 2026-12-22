import java.io.FileInputStream
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
// An isolated FOSS build reads the original signing files in place.
val signingRoot = System.getenv("BIFROST_SIGNING_ROOT")?.let { file(it) }
    ?: rootProject.projectDir
val keystorePropertiesFile = signingRoot.resolve("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// Java 25 links against libc++_shared. Use the selected Android NDK for
// both editions so clean FOSS builds need no checked-in JNI binaries.
val runtimeLibs = layout.buildDirectory.dir("generated/runtimeLibs")
val prepareRuntimeLibs = tasks.register<Sync>("prepareRuntimeLibs") {
    from(androidComponents.sdkComponents.ndkDirectory.map { it.dir("toolchains/llvm/prebuilt") }) {
        include("*/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so")
        eachFile { path = "arm64-v8a/$name" }
        includeEmptyDirs = false
    }
    into(runtimeLibs)
}
tasks.named("preBuild") { dependsOn(prepareRuntimeLibs) }

android {
    sourceSets.getByName("main").jniLibs.setSrcDirs(listOf(runtimeLibs))
    namespace = "com.arcadelabs.bifrost"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.arcadelabs.bifrost"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // The bundled JVM archives only exist for ARM64.
        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }

        externalNativeBuild {
            cmake {
                cppFlags += ""
            }
        }
    }

    signingConfigs {
        create("release") {
            if (hasReleaseKeystore) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = signingRoot.resolve("app").resolve(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
            // Some Flutter plugins contribute other ABIs independently.
            excludes += setOf("**/x86/**", "**/x86_64/**", "**/armeabi-v7a/**")
        }
    }

    // Android Lint crashes internally inside LintDriver under AGP 9.3.1 /
    // Kotlin 2.4.20 during release assembly. Re-enable once upstream resolves it.
    lint {
        checkReleaseBuilds = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_11)
    }
}

dependencies {
    implementation("org.tukaani:xz:1.9")
}

flutter {
    source = "../.."
}
