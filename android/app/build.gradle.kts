plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

android {
    namespace = "com.asheesh8.tradejournal"
    compileSdk { version = release(37) { minorApiLevel = 1 } }
    defaultConfig {
        applicationId = "com.asheesh8.tradejournal"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildFeatures { compose = true }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "keep.pro")
        }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    sourceSets {
        // The screens, which know nothing about Android.
        getByName("main") { kotlin.directories.add("src/shared/kotlin") }
        // Calls with made-up people, for trying the app out without a server.
        getByName("debug") { kotlin.directories.add("../data/src/pretend/kotlin") }
        // Whole days played through the screens.
        getByName("androidTest") { kotlin.directories.add("src/flows/kotlin") }
    }
}

dependencies {
    implementation(project(":data"))
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.13.1")
    // Brings messages to a phone whose app is closed.
    implementation("com.google.firebase:firebase-messaging:26.0.3")
    // Voices and cameras, straight from phone to phone.
    implementation("io.github.webrtc-sdk:android:150.7871.10")
    // Lets a call ring and behave like any other call on the phone.
    implementation("androidx.core:core-telecom:1.1.0")
    constraints {
        // Messaging brings a very old one, whose bug breaks choosing a picture and asking for permissions.
        implementation("androidx.fragment:fragment:1.8.9")
    }
    testImplementation(kotlin("test-junit"))
    androidTestImplementation(platform("androidx.compose:compose-bom:2026.12.00"))
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
}
