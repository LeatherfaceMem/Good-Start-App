import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = rootProject.file("key.properties")
val releaseSigning = Properties().apply {
    if (signingFile.isFile) {
        signingFile.inputStream().use(::load)
        getProperty("credentialsFile")?.let { path ->
            rootProject.file(path).inputStream().use(::load)
        }
    }
}
val storeSigningAvailable = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { !releaseSigning.getProperty(it).isNullOrBlank() } &&
    rootProject.file(releaseSigning.getProperty("storeFile")).isFile

android {
    namespace = "am.goodstart.good_start"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "am.goodstart.good_start"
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
        manifestPlaceholders["goodStartLabel"] = "Good Start"
        manifestPlaceholders["goodStartScheme"] = "goodstart"
    }

    flavorDimensions += "distribution"
    signingConfigs {
        if (storeSigningAvailable) create("store") {
            storeFile = rootProject.file(requireNotNull(releaseSigning.getProperty("storeFile")))
            storePassword = requireNotNull(releaseSigning.getProperty("storePassword"))
            keyAlias = requireNotNull(releaseSigning.getProperty("keyAlias"))
            keyPassword = requireNotNull(releaseSigning.getProperty("keyPassword"))
        }
    }
    productFlavors {
        create("production") {
            dimension = "distribution"
            signingConfig = signingConfigs.findByName("store")
        }
        create("qa") {
            dimension = "distribution"
            applicationIdSuffix = ".qa"
            signingConfig = signingConfigs.getByName("debug")
            manifestPlaceholders["goodStartLabel"] = "Good Start QA"
            manifestPlaceholders["goodStartScheme"] = "goodstart-qa"
        }
        create("review") {
            dimension = "distribution"
        }
        create("reviewqa") {
            dimension = "distribution"
            applicationIdSuffix = ".reviewqa"
            manifestPlaceholders["goodStartLabel"] = "Good Start Review QA"
            manifestPlaceholders["goodStartScheme"] = "goodstart-review-qa"
        }
    }

}

val requireProductionSigning = tasks.register("requireProductionSigning") {
    doLast {
        check(storeSigningAvailable) {
            "Production release requires the authorized upload key configured in android/key.properties."
        }
    }
}
tasks.configureEach {
    if (name in setOf("preProductionReleaseBuild", "packageProductionReleaseBundle", "packageProductionRelease")) {
        dependsOn(requireProductionSigning)
    }
}

androidComponents {
    beforeVariants { variant ->
        if (variant.buildType != "debug" &&
            variant.productFlavors.any { (_, flavor) -> flavor == "review" || flavor == "reviewqa" }
        ) {
            variant.enable = false
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.window:window:1.0.0")
    implementation("androidx.window:window-java:1.0.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
