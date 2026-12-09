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

// ── إضافةُ Gradle قديمةٌ في بعض الإضافات تُطلَب بنسخةٍ لا تُجلَب ──────────
// إضافات مثل file_picker تحمل buildscript قديماً يطلب نسخةً بعينها من
// Android Gradle Plugin. والشبكة هنا لا تصل إلى مستودعَي Google وMaven —
// فأيّ نسخةٍ ليست في الخزن المحلّي تُسقط البناء كلّه عند أول إضافة
// تطلبها، ولو كان التطبيق نفسه لا يحتاجها.
//
// والنسخة المطلوبة لا أثر لها في البناء: الإضافة تُطبَّق بمحمّل Flutter،
// وهذا المسار الصنفي يُحَلّ ولا يُستعمَل. فتُوجَّه إلى نسخةٍ مخزَّنة
// تستعملها إضافاتٌ أخرى في هذا المشروع نفسه.
// ── وإضافةٌ تُصرّح بـ compileSdk قديمٍ تُرفَع إلى ما يبنيه التطبيق ───────
// file_picker 8 يكتب «compileSdk 34» رقماً صريحاً لا متغيّراً، وإضافةٌ
// أخرى يعتمد عليها (flutter_plugin_android_lifecycle) تشترط 36 فما فوق —
// فيسقط البناء عند فحص بيانات AAR.
//
// والحلّ المعتاد — ترقية الإضافة — لا يمرّ هنا: نسخُها الأحدث تجرّ
// مكتبات androidx أجدّ، ومستودع Google محجوبٌ عن هذه الشبكة فلا تُجلَب.
// فيُرفَع الرقم في مكانه بدل جرّ شجرةٍ كاملة من التبعيات.
subprojects {
    if (name == "app") return@subprojects
    afterEvaluate {
        val android = extensions.findByName("android") ?: return@afterEvaluate
        val target = 36

        // الواجهتان معاً: الجديدة setCompileSdk(Int?) والقديمة
        // setCompileSdkVersion(int) — والإضافات هنا على الاثنتين.
        val setter = android.javaClass.methods.firstOrNull {
            it.name == "setCompileSdk" && it.parameterTypes.size == 1
        } ?: android.javaClass.methods.firstOrNull {
            it.name == "setCompileSdkVersion" &&
                it.parameterTypes.size == 1 &&
                it.parameterTypes[0] == Int::class.javaPrimitiveType
        }
        runCatching { setter?.invoke(android, target) }
    }
}

subprojects {
    buildscript.configurations.configureEach {
        resolutionStrategy.eachDependency {
            if (requested.group == "com.android.tools.build" &&
                requested.name == "gradle"
            ) {
                useVersion("8.6.0")
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
