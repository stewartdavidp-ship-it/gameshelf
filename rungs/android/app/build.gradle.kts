import java.io.File

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// The puzzles and the schedule live in one file, rungs/puzzles.json, served at gameshelf.co/rungs/puzzles.json. The website
// reads it, the app downloads it (PuzzleUpdates), and the build packs it as the app's built-in copy (assets/rungs-puzzles.json),
// so the website and both phone apps can't drift apart. rungs/tools/gen-puzzles.mjs checks it and makes the parity fixture.
val puzzlesFile = rootProject.file("../puzzles.json")
val parityFixture = rootProject.file("../ios/App/AppTests/parity-fixture.json")
val puzzlesAssets = layout.buildDirectory.dir("generated/rungsPuzzles")
val copyPuzzles by tasks.registering(Copy::class) {
    from(puzzlesFile)
    into(puzzlesAssets)
    rename { "rungs-puzzles.json" }
}

// Made by ServiceHouse's standard (tools/android.py). Version numbers come from the build (-PversionCode, -PversionName),
// never typed. Release signing: the upload key Keyhouse made on mini2 (kh keystore), in -PuploadKeyDir. Its password is read
// from its file at build time, never printed or stored in gradle.properties.
val uploadDir = (project.findProperty("uploadKeyDir") as String?)?.let { File(it) }

android {
    namespace = "com.runmast.rungs"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.runmast.rungs"
        minSdk = 28
        targetSdk = 36
        versionCode = ((project.findProperty("versionCode") ?: "1") as String).toInt()
        versionName = (project.findProperty("versionName") ?: "1.0") as String
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // Play Games' project id (Play Console > Play Games Services > Configuration). Public, not a secret.
        resValue("string", "game_services_project_id", (project.findProperty("playGamesProjectId") ?: "134497996073") as String)
    }

    signingConfigs {
        if (uploadDir != null && File(uploadDir, "upload.p12").exists()) {
            create("release") {
                storeFile = File(uploadDir, "upload.p12")
                storeType = "pkcs12"
                storePassword = File(uploadDir, "upload-password").readText().trim()
                keyAlias = "upload"
                keyPassword = File(uploadDir, "upload-password").readText().trim()
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release")
        }
    }

    sourceSets["main"].assets.srcDir(puzzlesAssets)

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures {
        compose = true
        buildConfig = true
        resValues = true
    }
    testOptions {
        unitTests.all {
            it.systemProperty("rungs.puzzles", puzzlesFile.absolutePath)
            it.systemProperty("rungs.fixture", parityFixture.absolutePath)
        }
    }
    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

kotlin {
    jvmToolchain(21)
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

tasks.named("preBuild") { dependsOn(copyPuzzles) }
afterEvaluate {
    tasks.matching { it.name.startsWith("merge") && it.name.endsWith("Assets") }.configureEach { dependsOn(copyPuzzles) }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.06.01")
    implementation(composeBom)
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.1")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.10.2")
    implementation("com.google.android.gms:play-services-games-v2:21.0.0")

    testImplementation("junit:junit:4.13.2")

    androidTestImplementation(composeBom)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test:rules:1.6.1")
    androidTestImplementation("androidx.test.espresso:espresso-intents:3.6.1")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
