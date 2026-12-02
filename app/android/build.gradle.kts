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
// IP-7 M4: Android lint crashes while parsing a Javadoc comment in
// image_picker_android (ExifDataCopier.java: NoSuchMethodError in lint's
// JavaDocParser; CI run 46905687307, JDK 17). It is a lint tool bug, not a
// finding. Only the lintVital tasks of that one plugin are skipped; the app
// module's own lint and the release build are unchanged.
subprojects {
    if (project.name == "image_picker_android") {
        tasks.configureEach {
            if (name.startsWith("lintVital")) {
                enabled = false
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
