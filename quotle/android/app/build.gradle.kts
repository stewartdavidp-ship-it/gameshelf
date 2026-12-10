import java.io.File

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// The website is the source of truth for the quotes and the daily order (quotle/index.html + quotle.info's feed).
// quotle/ios/tools/gen-quotes.mjs makes one copy of them for both phone apps; the Android build packs that same file, and
// tests against the same day-by-day fixture, so the two apps and the website can't drift apart.
val quotesFile = rootProject.file("../ios/App/App/quotle-data.json")
val parityFixture = rootProject.file("../ios/App/AppTests/parity-fixture.json")
val quotesAssets = layout.buildDirectory.dir("generated/quotleData")
val copyQuotes by tasks.registering(Copy::class) {
    from(quotesFile)
    into(quotesAssets)
}

// Made by ServiceHouse's standard (tools/android.py). Version numbers come from the build (-PversionCode, -PversionName),
// never typed. Release signing: the upload key Keyhouse made on mini2 (kh keystore), in -PuploadKeyDir. Its password is read
// from its file at build time, never printed or stored in gradle.properties.
val uploadDir = (project.findProperty("uploadKeyDir") as String?)?.let { File(it) }

android {
    namespace = "com.runmast.quotle"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.runmast.quotle"
        minSdk = 28
        targetSdk = 36
        versionCode = ((project.findProperty("versionCode") ?: "1") as String).toInt()
        versionName = (project.findProperty("versionName") ?: "1.0") as String
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // Play Games' project id (Play Console > Play Games Services). Empty until it exists: Quotle then plays without it.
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

    sourceSets["main"].assets.srcDir(quotesAssets)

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
            it.systemProperty("quotle.data", quotesFile.absolutePath)
            it.systemProperty("quotle.fixture", parityFixture.absolutePath)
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

tasks.named("preBuild") { dependsOn(copyQuotes) }
afterEvaluate {
    tasks.matching { it.name.startsWith("merge") && it.name.endsWith("Assets") }.configureEach { dependsOn(copyQuotes) }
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
