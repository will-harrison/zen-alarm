// Pure Kotlin/JVM: the same alarm rules as the iOS ZenCore package, unit-tested without Android.
plugins {
    id("org.jetbrains.kotlin.jvm")
}

kotlin { jvmToolchain(17) }

dependencies {
    testImplementation("junit:junit:4.13.2")
}
