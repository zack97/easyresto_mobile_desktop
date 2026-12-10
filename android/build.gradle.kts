import com.android.build.api.dsl.ApplicationExtension
import com.android.build.api.variant.LibraryAndroidComponentsExtension

plugins {
    id("com.android.application") apply false
}

allprojects {
    repositories {
        google {
            content {
                excludeGroupByRegex("org\\.jetbrains(\\..*)?")
                excludeGroup("io.flutter")
            }
        }
        mavenCentral {
            content {
                excludeGroup("io.flutter")
            }
        }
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

    if (name == "printing") {
        pluginManager.withPlugin("com.android.library") {
            extensions.getByType<LibraryAndroidComponentsExtension>().finalizeDsl { library ->
                // Printing 5.15.1 sets its namespace only when exposed through the legacy Android DSL.
                if (library.namespace == null) {
                    library.namespace = "net.nfet.flutter.printing"
                }
                library.compileSdk =
                    rootProject.project(":app").extensions.getByType<ApplicationExtension>().compileSdk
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
