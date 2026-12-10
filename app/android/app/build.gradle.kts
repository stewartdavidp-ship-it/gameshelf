import java.io.File

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// The website is the source of truth for the game list and the paste parsers (app/catalog.json and app/index.html).
// app/ios/tools/gen-data.mjs makes one copy of them for both phone apps; this build packs those same files, so the iPhone
// and Android apps can't drift apart.
val iosResources = rootProject.file("../ios/App/App/Resources")
val fixtures = rootProject.file("../ios/App/AppTests/Fixtures")
val dataAssets = layout.buildDirectory.dir("generated/shelfData")
val copyData by tasks.registering(Copy::class) {
    from(File(iosResources, "catalog.json"), File(iosResources, "parsers.js"))
    into(dataAssets)
}

// Made by ServiceHouse's standard (tools/android.py). Version numbers come from the build (-PversionCode, -PversionName),
// never typed. Release signing: the upload key Keyhouse made on mini2 (kh keystore), in -PuploadKeyDir. Its password is read
// from its file at build time, never printed or stored in gradle.properties.
val uploadDir = (project.findProperty("uploadKeyDir") as String?)?.let { File(it) }

android {
    namespace = "com.runmast.gameshelf"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.runmast.gameshelf"
        minSdk = 28
        targetSdk = 36
        versionCode = ((project.findProperty("versionCode") ?: "1") as String).toInt()
        versionName = (project.findProperty("versionName") ?: "1.0") as String
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // Play Games' project id (Play Console > Play Games Services). Empty until it exists: Game Shelf then works without it.
        resValue("string", "game_services_project_id", (project.findProperty("playGamesProjectId") ?: "") as String)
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

    sourceSets["main"].assets.srcDir(dataAssets)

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
            it.systemProperty("shelf.fixtures", fixtures.absolutePath)
            it.systemProperty("shelf.catalog", File(iosResources, "catalog.json").absolutePath)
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

tasks.named("preBuild") { dependsOn(copyData) }
afterEvaluate {
    tasks.matching { it.name.startsWith("merge") && it.name.endsWith("Assets") }.configureEach { dependsOn(copyData) }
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
    // The paste parsers are the website's JavaScript, run in Android's own sandboxed JavaScript engine (from WebView).
    implementation("androidx.javascriptengine:javascriptengine:1.0.0")
    implementation("androidx.concurrent:concurrent-futures-ktx:1.2.0")
    // The home-screen widget.
    implementation("androidx.glance:glance-appwidget:1.1.1")

    testImplementation("junit:junit:4.13.2")

    androidTestImplementation(composeBom)
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test:rules:1.6.1")
    androidTestImplementation("androidx.test.espresso:espresso-intents:3.6.1")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
