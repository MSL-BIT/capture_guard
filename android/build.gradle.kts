import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile

group = "dev.captureguard.capture_guard"
version = "1.0-SNAPSHOT"

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// The versions of the Android and Kotlin Gradle plugins come from the host app.
// Do not pin them here: a second copy of AGP breaks the build.
plugins {
    id("com.android.library")
}

// AGP 9 compiles Kotlin by itself and then rejects the Kotlin plugin. Older
// versions, or AGP 9 with built-in Kotlin turned off, need the plugin.
val hasBuiltInKotlin =
    androidComponents.pluginVersion.major >= 9 &&
        providers.gradleProperty("android.builtInKotlin").orNull?.toBoolean() != false
if (!hasBuiltInKotlin) {
    apply(plugin = "org.jetbrains.kotlin.android")
}

android {
    namespace = "dev.captureguard.capture_guard"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 24
    }
}

// Set on the tasks, since this works with and without built-in Kotlin.
tasks.withType<KotlinJvmCompile>().configureEach {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}
