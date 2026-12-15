package io.github.yildizib.mirrorline.server

import com.tngtech.archunit.core.importer.ImportOption
import com.tngtech.archunit.junit.AnalyzeClasses
import com.tngtech.archunit.junit.ArchTest
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses
import io.github.yildizib.mirrorline.account.application.RegistrationService
import io.github.yildizib.mirrorline.account.domain.AccountSecurityPolicy

@AnalyzeClasses(
    packagesOf = [MirrorLineServer::class, RegistrationService::class, AccountSecurityPolicy::class],
    importOptions = [ImportOption.DoNotIncludeTests::class],
)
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
                "kotlinx..",
                "tools.jackson..",
                "com.fasterxml.jackson..",
                "..infrastructure..",
                "..presentation..",
            )

    @ArchTest
    val domainDoesNotDependOnApplication =
        noClasses()
            .that()
            .resideInAPackage("..domain..")
            .should()
            .dependOnClassesThat()
            .resideInAPackage("..application..")
}
