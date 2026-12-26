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

    val fixProguard = Action<Project> {
        if (hasProperty("android")) {
            val android = extensions.findByName("android") as? com.android.build.gradle.BaseExtension
            android?.buildTypes?.forEach { buildType ->
                val files = buildType.proguardFiles
                val badFile = files.find { it.name == "proguard-android.txt" }
                if (badFile != null) {
                    files.remove(badFile)
                    files.add(android.getDefaultProguardFile("proguard-android-optimize.txt"))
                }
            }
        }
    }

    if (project.state.executed) {
        fixProguard.execute(project)
    } else {
        project.afterEvaluate(fixProguard)
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
