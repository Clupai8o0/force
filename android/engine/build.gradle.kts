import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
}

// The signing key stays outside the repo, which is public. Without it, release builds are unsigned.
val signing = Properties().apply {
    val file = File(System.getProperty("user.home"), ".config/force/signing.properties")
    if (file.isFile) {
        file.inputStream().use { load(it) }
    }
}

android {
    namespace = "com.clupai.force.engine"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.clupai.force.engine"
        minSdk = 31
        targetSdk = 37
        versionCode = 1
        versionName = "2.0"
    }

    // The colours, the theme and the plain views are Force's own (D19, D43).
    sourceSets["main"].apply {
        kotlin.srcDir("../shared/src/main/java")
        res.srcDir("../shared/src/main/res")
    }

    signingConfigs {
        if (!signing.isEmpty) {
            create("release") {
                storeFile = file(signing.getProperty("storeFile"))
                keyAlias = signing.getProperty("keyAlias")
                storePassword = signing.getProperty("password")
                keyPassword = signing.getProperty("password")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = signingConfigs.findByName("release")
        }
    }

    lint {
        abortOnError = true
        warningsAsErrors = true
        disable += setOf(
            "GradleDependency",
            "NewerVersionAvailable",
            "AndroidGradlePluginVersion",
            "ViewConstructor", // There are no XML layouts, so nothing inflates these views.
        )
    }
}

// Without this, Gradle skips the tests when only the shared cases have changed.
tasks.withType<Test>().configureEach {
    inputs.file(rootProject.file("../engine/cases.json")).withPathSensitivity(PathSensitivity.NONE)
    providers.environmentVariable("FORCE_ENGINE_MORE_CASES").orNull?.takeIf { it.isNotEmpty() }?.let {
        val extra = rootProject.file(it)
        inputs.file(extra).withPathSensitivity(PathSensitivity.NONE)
        environment("FORCE_ENGINE_MORE_CASES", extra.absolutePath)
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}
