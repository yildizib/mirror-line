package io.github.yildizib.mirrorline.server

import com.tngtech.archunit.junit.AnalyzeClasses
import com.tngtech.archunit.junit.ArchTest
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses

@AnalyzeClasses(packagesOf = [MirrorLineServer::class])
class ServerArchitectureTest {
    @ArchTest
    val coreDoesNotDependOnFrameworks =
        noClasses()
            .that()
            .resideInAnyPackage("..domain..", "..application..")
            .should()
            .dependOnClassesThat()
            .resideInAnyPackage(
                "org.springframework..",
                "org.hibernate..",
                "jakarta.persistence..",
                "io.ktor..",
                "..infrastructure..",
                "..presentation..",
            ).allowEmptyShould(true)

    @ArchTest
    val domainDoesNotDependOnApplication =
        noClasses()
            .that()
            .resideInAPackage("..domain..")
            .should()
            .dependOnClassesThat()
            .resideInAPackage("..application..")
            .allowEmptyShould(true)
}
