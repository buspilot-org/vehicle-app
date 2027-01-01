plugins {
    id("com.android.application") version "9.3.1"
}

android {
    namespace = "org.buspilot.cardata"
    compileSdk = 37

    defaultConfig {
        // Its own app, next to Crew on the same phone.
        applicationId = "org.buspilot.cardata"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // The versions of Crew.
    implementation("androidx.car.app:app:1.7.0")
    implementation("androidx.car.app:app-projected:1.7.0")
    testImplementation("junit:junit:4.13.2")
}
