// CYN para Kotlin: biblioteca JVM sin dependencias, utilizable tal cual desde Android.
plugins {
    kotlin("jvm") version "2.2.10"
    application
    `maven-publish`
}

group = "com.cynaxia.cyn"
version = "0.1.0"

java {
    sourceCompatibility = JavaVersion.VERSION_11
    targetCompatibility = JavaVersion.VERSION_11
}
kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11) } }

application { mainClass.set("com.cynaxia.cyn.MainKt") }

dependencies {
    testImplementation(kotlin("test"))
    testImplementation("com.google.code.gson:gson:2.13.1")
}

tasks.test {
    useJUnitPlatform()
    systemProperty("cyn.conformance", file("../conformance").absolutePath)
    inputs.dir("../conformance")
}

publishing { publications { create<MavenPublication>("maven") { from(components["java"]) } } }
