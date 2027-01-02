import org.jetbrains.kotlin.gradle.dsl.JvmTarget

// Trading days, limits and everything kept. Plain Kotlin, so it is tested without a phone.
plugins {
    id("org.jetbrains.kotlin.jvm")
    id("org.jetbrains.kotlin.plugin.serialization")
}

kotlin { compilerOptions { jvmTarget = JvmTarget.JVM_17 } }
java { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }

dependencies {
    api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.1")
    api("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.10.2")
    // Java has no way to keep a line open to the server that Android also knows.
    implementation("com.squareup.okhttp3:okhttp:5.5.1")
    testImplementation(kotlin("test-junit"))
}

// Stands in for the server and for sound, here and in test builds of the app.
sourceSets { test { kotlin.srcDir("src/pretend/kotlin") } }

tasks.test { testLogging { events("failed"); exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL } }

// The days both apps play are read from outside this folder, so a changed answer has to run the tests again.
tasks.test { inputs.file(rootProject.file("../shared/example-days.json")) }
