package io.github.yildizib.mirrorline.client.resources

import org.w3c.dom.Document
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlin.test.fail

// Gradle runs JVM tests from the module directory, so the resource root is module-relative.
class StringResourceParityTest {
    private val resourceRoot = File("src/commonMain/composeResources")

    @Test
    fun everyKeyExistsInBothLanguages() {
        val english = readLanguage("values")
        val turkish = readLanguage("values-tr")

        assertEquals(english.keys.sorted(), turkish.keys.sorted(), "English and Turkish keys differ")
    }

    @Test
    fun everyKeyHasTheSamePlaceholdersInBothLanguages() {
        val english = readLanguage("values")
        val turkish = readLanguage("values-tr")

        val mismatches =
            english.keys.filter { key ->
                val translated = turkish[key] ?: return@filter false
                placeholders(english.getValue(key)) != placeholders(translated)
            }

        assertTrue(mismatches.isEmpty(), "Placeholders differ for: $mismatches")
    }

    @Test
    fun everyLanguageDefinesEachKeyOnlyOnce() {
        listOf("values", "values-tr").forEach { language ->
            val names = stringFiles(language).flatMap { readStrings(it).keys }

            val duplicates = names.groupBy { it }.filterValues { it.size > 1 }.keys
            assertTrue(duplicates.isEmpty(), "$language defines keys more than once: $duplicates")
        }
    }

    @Test
    fun everyStringFileHasOnlyStringEntries() {
        listOf("values", "values-tr").forEach { language ->
            stringFiles(language).forEach { file ->
                val unexpected = unexpectedChildren(file)
                assertTrue(unexpected.isEmpty(), "${file.path} contains unsupported entries: $unexpected")
            }
        }
    }

    private fun readLanguage(language: String): Map<String, String> =
        stringFiles(language).flatMap { readStrings(it).entries }.associate { it.key to it.value }

    private fun stringFiles(language: String): List<File> {
        val directory = File(resourceRoot, language)
        if (!directory.isDirectory) fail("Missing resource directory: ${directory.path}")
        val files = directory.listFiles { file -> file.extension == "xml" }.orEmpty()
        return files.sortedBy { it.name }
    }

    private fun readStrings(file: File): Map<String, String> {
        val elements = document(file).getElementsByTagName("string")
        return (0 until elements.length).associate { index ->
            val element = elements.item(index) as Element
            element.getAttribute("name") to element.textContent
        }
    }

    private fun unexpectedChildren(file: File): List<String> {
        val children = document(file).documentElement.childNodes
        return (0 until children.length)
            .map { children.item(it) }
            .filterIsInstance<Element>()
            .filter { it.tagName != "string" }
            .map { it.tagName }
    }

    private fun document(file: File): Document {
        val builder = DocumentBuilderFactory.newInstance().newDocumentBuilder()
        return builder.parse(file).also { it.documentElement.normalize() }
    }

    private fun placeholders(value: String): List<String> {
        val matches = PLACEHOLDER.findAll(value).map { it.value }.toList()
        return matches.sorted()
    }

    private companion object {
        val PLACEHOLDER = Regex("""%(\d+\$)?[-#+ 0,(]*\d*(\.\d+)?[a-zA-Z%]""")
    }
}
