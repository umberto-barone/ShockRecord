allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // Force a specific version of androidx.core to resolve dependency conflicts,
    // which is the cause of the native crash (NoSuchMethodError).
    project.configurations.all {
        resolutionStrategy {
            eachDependency {
                if (requested.group == "androidx.core") {
                    useVersion("1.13.1") // Using a stable version that solves the handwriting crash
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
