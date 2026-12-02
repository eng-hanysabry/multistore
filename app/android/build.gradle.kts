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
// TEMPORARY WORKAROUND (IP-7 M4). Android lint crashes while parsing a Javadoc
// comment in image_picker_android (ExifDataCopier.java: NoSuchMethodError in
// lint's JavaDocParser; CI run 46905687307, JDK 17). It is a lint tool bug, not
// a finding, and it is bypassed, not proven clean: ONLY the single task
// `:image_picker_android:lintVitalAnalyzeRelease` is disabled. Every other
// task, the app module's own lint, versions and the workflow are unchanged.
// Remove this block when the lint tool bug is fixed or image_picker_android
// moves to a version whose sources lint can parse.
subprojects {
    if (project.name == "image_picker_android") {
        tasks.configureEach {
            if (name == "lintVitalAnalyzeRelease") {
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
