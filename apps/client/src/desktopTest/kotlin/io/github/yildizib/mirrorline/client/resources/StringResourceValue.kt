package io.github.yildizib.mirrorline.client.resources

import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

internal fun stringResourceValue(
    language: String,
    file: String,
    name: String,
): String? {
    // Gradle runs JVM tests from the module directory, so the resource root is module-relative.
    val document =
        DocumentBuilderFactory
            .newInstance()
            .newDocumentBuilder()
            .parse(File("src/commonMain/composeResources/$language/$file"))
    val strings = document.getElementsByTagName("string")
    return (0 until strings.length)
        .map { strings.item(it) as Element }
        .firstOrNull { it.getAttribute("name") == name }
        ?.textContent
}
