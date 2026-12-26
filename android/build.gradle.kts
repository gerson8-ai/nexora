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
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
subprojects {
    afterEvaluate {
        if (project.hasProperty("android")) {
            val android = project.extensions.findByName("android") as? com.android.build.gradle.BaseExtension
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
}
