import java.util.Properties

/** 本机的 local.properties（不进仓库）：阿里云移动推送的 emas.appKey、emas.appSecret 放这里，没填就不初始化推送 */
val localProperties = Properties().apply {
    rootProject.file("local.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.zwjsg.zwjsg_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications（每晚结算提醒）要求开启
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.zwjsg.zwjsg_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("String", "EMAS_APP_KEY", "\"${localProperties.getProperty("emas.appKey", "")}\"")
        buildConfigField("String", "EMAS_APP_SECRET", "\"${localProperties.getProperty("emas.appSecret", "")}\"")
    }

    buildFeatures {
        buildConfig = true
    }

    // 听狗叫的声音分类模型（assets/yamnet.tflite）不压缩：SoundClassifier 直接把它映射进内存
    androidResources {
        noCompress += "tflite"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // 听狗叫：在手机上跑声音分类模型 YAMNet（SoundClassifier.kt）。Google 的 LiteRT，就是原来的 TensorFlow Lite
    implementation("com.google.ai.edge.litert:litert:1.4.2")
    // 推送（汪一下）：阿里云移动推送，只用它自己的通道（厂商通道上架前再接）
    implementation("com.aliyun.ams:alicloud-android-push:4.0.1")
    // 拍照形象：App 里的相机（照片只在内存里，不写文件），CartoonCameraActivity.kt。Google 的 CameraX，Apache 2.0
    implementation("androidx.camera:camera-core:1.5.3")
    implementation("androidx.camera:camera-camera2:1.5.3")
    implementation("androidx.camera:camera-lifecycle:1.5.3")
    implementation("androidx.camera:camera-view:1.5.3")
}
