// idea_atlas: some plugins still compile against old Android APIs; force 36.
subprojects {
    afterEvaluate {
        if (name != "app") {
            val ext = extensions.findByName("android")
            val setter = ext?.javaClass?.methods?.firstOrNull {
                it.name == "setCompileSdk" && it.parameterCount == 1
            }
            setter?.invoke(ext, 36)
        }
    }
}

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
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
