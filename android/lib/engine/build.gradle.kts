import com.android.build.api.dsl.LibraryExtension
import org.gradle.process.ExecOperations
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import javax.inject.Inject

plugins {
    alias(libs.plugins.agp.library)
}

val ndkRelease = tools.versions.ndk.get()
val oldestSdk = providers.gradleProperty("projectMinSdk").get().toInt()

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_11)
    }
}

configure<LibraryExtension> {
    namespace = "org.nepalopensystems.akshar.engine"
    compileSdk {
        version = release(providers.gradleProperty("projectCompileSdk").get().toInt()) {
            minorApiLevel = providers.gradleProperty("projectCompileSdkMinor").get().toInt()
        }
    }
    ndkVersion = ndkRelease

    defaultConfig {
        minSdk = oldestSdk
        consumerProguardFiles("rules.pro")
    }
    buildTypes {
        create("beta")
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
}

/** Builds the shared Rust engine for each kind of phone, and the Kotlin code that calls it. */
abstract class CargoTask @Inject constructor(private val exec: ExecOperations) : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sources: ConfigurableFileCollection

    @get:Internal
    abstract val crate: DirectoryProperty

    @get:Internal
    abstract val compilers: DirectoryProperty

    @get:Input
    abstract val sdkFloor: Property<Int>

    @get:Input
    abstract val ndk: Property<String>

    @get:Input
    abstract val phones: MapProperty<String, String>

    @get:OutputDirectory
    abstract val libraries: DirectoryProperty

    @get:OutputDirectory
    abstract val bindings: DirectoryProperty

    @TaskAction
    fun build() {
        val folder = crate.get().asFile
        // An app started outside a terminal does not have cargo on its path.
        val cargo = File(System.getProperty("user.home"), ".cargo/bin/cargo").path
        libraries.get().asFile.deleteRecursively()
        bindings.get().asFile.deleteRecursively()
        phones.get().forEach { (abi, target) ->
            val clang = compilers.file("$target${sdkFloor.get()}-clang").get().asFile.path
            exec.exec {
                workingDir = folder
                environment("CARGO_TARGET_${target.uppercase().replace('-', '_')}_LINKER", clang)
                commandLine(cargo, "build", "--quiet", "--release", "--locked", "--lib", "--target", target)
            }
            File(folder, "target/$target/release/$LIBRARY")
                .copyTo(libraries.file("$abi/$LIBRARY").get().asFile, overwrite = true)
        }
        exec.exec {
            workingDir = folder
            commandLine(
                cargo, "run", "--quiet", "--release", "--locked", "--features", "bindgen",
                "--bin", "uniffi-bindgen", "--", "generate", "--language", "kotlin", "--no-format",
                "--out-dir", bindings.get().asFile.path,
                libraries.get().asFile.walk().first { it.name == LIBRARY }.path,
            )
        }
    }

    private companion object {
        const val LIBRARY = "libakshar_engine.so"
    }
}

androidComponents {
    val host = if (System.getProperty("os.name").startsWith("Mac")) "darwin-x86_64" else "linux-x86_64"
    val rust = rootProject.layout.projectDirectory.dir("../engine")
    val cargo = tasks.register<CargoTask>("cargo") {
        crate = rust
        sources.from(rust.dir("src"), rust.file("Cargo.toml"), rust.file("Cargo.lock"), rust.file("uniffi.toml"))
        compilers = sdkComponents.sdkDirectory.map { it.dir("ndk/$ndkRelease/toolchains/llvm/prebuilt/$host/bin") }
        sdkFloor = oldestSdk
        ndk = ndkRelease
        phones = mapOf("arm64-v8a" to "aarch64-linux-android", "x86_64" to "x86_64-linux-android")
    }
    onVariants { variant ->
        variant.sources.jniLibs?.addGeneratedSourceDirectory(cargo, CargoTask::libraries)
        variant.sources.kotlin?.addGeneratedSourceDirectory(cargo, CargoTask::bindings)
    }
}

dependencies {
    implementation(libs.androidx.annotation)
    api(variantOf(libs.jna) { artifactType("aar") })
}
