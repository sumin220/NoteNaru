import java.util.Properties

plugins { id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose") }
android {
    namespace = "personal.notenaru"
    compileSdk = 36
    defaultConfig { applicationId = "personal.notenaru"; minSdk = 29; targetSdk = 36; versionCode = 1; versionName = "0.1.0"; ndk { abiFilters += "arm64-v8a" } }
    val signingFile = rootProject.file("../.release-private/signing.properties")
    if (signingFile.exists()) {
        val secrets = Properties().apply { signingFile.inputStream().use { load(it) } }
        signingConfigs.create("upload") {
            storeFile = rootProject.file("../.release-private/upload.p12")
            storePassword = secrets.getProperty("storePassword")
            keyAlias = "upload"
            keyPassword = secrets.getProperty("storePassword")
        }
    }
    buildTypes.getByName("release") {
        signingConfig = signingConfigs.findByName("upload")
        isDebuggable = false
    }
    buildFeatures { compose = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    packaging { jniLibs.useLegacyPackaging = false; resources.excludes += "/META-INF/{AL2.0,LGPL2.1}" }
}
dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.04.01"))
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.compose.material3:material3")
    implementation("net.java.dev.jna:jna:5.17.0@aar")
    testImplementation("junit:junit:4.13.2")
}

// Fail closed: a release must never silently fall back to an unsigned/debug build.
gradle.taskGraph.whenReady {
    if (allTasks.any { it.name.contains("Release") && (it.name.startsWith("bundle") || it.name.startsWith("package") || it.name.startsWith("assemble")) }) {
        check(file("../../.release-private/signing.properties").exists()) { "Run make release-key first; no debug signing fallback." }
    }
}
