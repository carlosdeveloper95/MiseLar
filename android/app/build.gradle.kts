import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Chave de assinatura (upload key) para a Play Store. Vem de android/key.properties
// (nunca vai para o git) ou, na integração contínua, de variáveis de ambiente.
// Sem chave, a versão release é assinada com a chave de debug (só para testar localmente).
val propriedadesChave = Properties().apply {
    val ficheiro = rootProject.file("key.properties")
    if (ficheiro.exists()) ficheiro.inputStream().use { load(it) }
}
fun valorChave(nome: String, variavel: String): String? =
    propriedadesChave.getProperty(nome) ?: System.getenv(variavel)
val ficheiroChave = valorChave("storeFile", "ANDROID_KEYSTORE_PATH")
val temChave = ficheiroChave != null && file(ficheiroChave).exists()

android {
    namespace = "pt.stocklar.stocklar"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Identificador na Play Store: não se pode mudar depois do primeiro envio.
        applicationId = "pt.stocklar.stocklar"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (temChave) {
            create("release") {
                storeFile = file(ficheiroChave!!)
                storePassword = valorChave("storePassword", "ANDROID_KEYSTORE_PASSWORD")
                keyAlias = valorChave("keyAlias", "ANDROID_KEY_ALIAS")
                keyPassword = valorChave("keyPassword", "ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (temChave) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("StockLar: sem android/key.properties — release assinada com a chave de debug.")
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
