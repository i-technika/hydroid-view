plugins {
    id("com.android.application")
}

android {
    namespace = "com.itechnika.hydroid.view.golden"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.itechnika.hydroid.view.golden"
        minSdk = 24
        targetSdk = 37
        versionCode = 1
        versionName = "1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    androidTestImplementation("androidx.constraintlayout:constraintlayout:2.2.2")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
}
