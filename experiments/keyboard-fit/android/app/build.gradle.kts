import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.application)
}

android {
    namespace = "org.nepalopensystems.akshar.fit"
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        applicationId = "org.nepalopensystems.akshar.fit"
        minSdk = 26
        targetSdk = 37
        versionCode = 1
        versionName = "0.0.1"
        // One ABI, so the APK is the size that one 64-bit phone would get.
        ndk { abiFilters += "arm64-v8a" }
    }

    buildTypes {
        release {
            // A throwaway build that is only measured, so the debug key is enough.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }

    // The models are memory-mapped straight out of the APK, which only works on uncompressed files.
    androidResources { noCompress += "tflite" }

    lint {
        abortOnError = true
        warningsAsErrors = true
        // The APK is for one phone ABI on purpose, and the app stores nothing that could be backed up.
        disable += listOf("ChromeOsAbiSupport", "DataExtractionRules")
    }

    testOptions {
        unitTests.all { it.useJUnitPlatform() }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_21
        allWarningsAsErrors = true
    }
}

/** Copies the model that `../model` makes into the app's assets. */
abstract class CopyModelTask : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.NAME_ONLY)
    abstract val models: ConfigurableFileCollection

    @get:OutputDirectory
    abstract val assets: DirectoryProperty

    @get:Inject
    abstract val files: FileSystemOperations

    @TaskAction
    fun copy() {
        val missing = models.files.filterNot { it.isFile }.map { it.name }
        if (missing.isNotEmpty()) {
            throw GradleException(
                "Missing model files $missing. Make them first: " +
                    "cd experiments/keyboard-fit/model && uv run make_model.py",
            )
        }
        files.sync {
            from(models)
            into(assets)
        }
    }
}

val copyModel = tasks.register<CopyModelTask>("copyModel") {
    val out = rootProject.layout.projectDirectory.dir("../model/out")
    models.from(listOf("encoder.tflite", "decoder.tflite", "source.txt", "target.txt").map { out.file(it) })
}

androidComponents {
    onVariants { variant ->
        variant.sources.assets?.addGeneratedSourceDirectory(copyModel, CopyModelTask::assets)
    }
}

dependencies {
    implementation(libs.litert)

    testImplementation(libs.junit.jupiter)
    testRuntimeOnly(libs.junit.launcher)
}
