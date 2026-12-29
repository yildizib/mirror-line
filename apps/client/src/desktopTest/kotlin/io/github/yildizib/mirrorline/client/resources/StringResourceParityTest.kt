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
    fun everyKeyExistsInBothLanguagesWithTheSameKind() {
        val english = readLanguage("values").associate { it.name to it.kind }
        val turkish = readLanguage("values-tr").associate { it.name to it.kind }

        assertEquals(english, turkish, "English and Turkish keys or kinds differ")
    }

    @Test
    fun everyKeyHasTheSamePlaceholdersInBothLanguages() {
        val english = readLanguage("values")
        val turkish = readLanguage("values-tr").associateBy { it.name }

        val mismatches =
            english
                .filter { entry -> hasPlaceholderMismatch(entry, turkish[entry.name]) }
                .map { it.name }

        assertTrue(mismatches.isEmpty(), "Placeholders differ or vary between plural items for: $mismatches")
    }

    @Test
    fun everyLanguageDefinesEachKeyOnlyOnce() {
        listOf("values", "values-tr").forEach { language ->
            val names = readLanguage(language).map { it.name }

            val duplicates = names.groupBy { it }.filterValues { it.size > 1 }.keys
            assertTrue(duplicates.isEmpty(), "$language defines keys more than once: $duplicates")
        }
    }

    // Compose shows the XML text as written, so an Android-style escape such as \' would show its backslash.
    @Test
    fun noTextContainsABackslashEscape() {
        listOf("values", "values-tr").forEach { language ->
            val escaped =
                readLanguage(language)
                    .filter { entry -> entry.texts.any { '\\' in it } }
                    .map { it.name }
            assertTrue(escaped.isEmpty(), "$language text contains a backslash shown to the user: $escaped")
        }
    }

    @Test
    fun everyResourceUsesASupportedTag() {
        listOf("values", "values-tr").forEach { language ->
            stringFiles(language).forEach { file ->
                val unsupported = unsupportedNodes(file)
                assertTrue(unsupported.isEmpty(), "${file.path} contains unsupported entries: $unsupported")
            }
        }
    }

    @Test
    fun percentSignInTextIsNotAPlaceholder() {
        assertEquals(emptyList(), placeholdersOf("50% discount"))
        assertEquals(listOf("%1\$d", "%2\$s"), placeholdersOf("%2\$s costs %1\$d%"))
    }

    private fun readLanguage(language: String): List<ResourceEntry> = stringFiles(language).flatMap { readEntries(it) }

    private fun stringFiles(language: String): List<File> {
        val directory = File(resourceRoot, language)
        if (!directory.isDirectory) fail("Missing resource directory: ${directory.path}")
        val files = directory.listFiles { file -> file.extension == "xml" }.orEmpty()
        return files.sortedBy { it.name }
    }

    private fun readEntries(file: File): List<ResourceEntry> =
        childElements(document(file).documentElement).mapNotNull { element -> resourceEntry(element) }

    private fun unsupportedNodes(file: File): List<String> =
        childElements(document(file).documentElement).flatMap { entry -> unsupportedProblems(entry) }
}

// Unsupported tags are reported by their own test; resourceEntry skips them.
private fun resourceEntry(element: Element): ResourceEntry? =
    when (element.tagName) {
        "string" -> singleEntry(element)
        "plurals" -> pluralEntry(element)
        else -> null
    }

private fun singleEntry(element: Element): ResourceEntry =
    ResourceEntry(ResourceKind.Single, element.getAttribute("name"), listOf(element.textContent))

private fun pluralEntry(element: Element): ResourceEntry =
    ResourceEntry(ResourceKind.Plural, element.getAttribute("name"), childElements(element).map { it.textContent })

private fun unsupportedProblems(entry: Element): List<String> =
    when (entry.tagName) {
        "string" -> emptyList()
        "plurals" -> pluralProblems(entry)
        else -> listOf(entry.tagName)
    }

private fun pluralProblems(plurals: Element): List<String> {
    val name = plurals.getAttribute("name")
    val items = childElements(plurals)
    if (items.isEmpty()) return listOf("plurals '$name' has no items")
    return items.mapNotNull { item -> itemProblem(name, item) }
}

private fun itemProblem(
    plurals: String,
    item: Element,
): String? =
    when {
        item.tagName != "item" -> "plurals '$plurals' contains <${item.tagName}>"
        item.getAttribute("quantity").isEmpty() -> "plurals '$plurals' has an item without quantity"
        else -> null
    }

// Plural items may use different quantity forms per language, so each language's items must agree
// on their placeholders, and the agreed set is then compared across languages.
private fun hasPlaceholderMismatch(
    english: ResourceEntry,
    translated: ResourceEntry?,
): Boolean {
    if (translated == null) return false
    val englishSet = placeholderSet(english)
    return englishSet == null || englishSet != placeholderSet(translated)
}

private fun placeholderSet(entry: ResourceEntry): List<String>? {
    val variants = entry.texts.map { placeholdersOf(it) }.distinct()
    return variants.singleOrNull()
}

private fun childElements(parent: Element): List<Element> {
    val children = parent.childNodes
    return (0 until children.length).mapNotNull { children.item(it) as? Element }
}

private fun document(file: File): Document {
    val builder = DocumentBuilderFactory.newInstance().newDocumentBuilder()
    return builder.parse(file).also { it.documentElement.normalize() }
}

private data class ResourceEntry(
    val kind: ResourceKind,
    val name: String,
    val texts: List<String>,
)

private enum class ResourceKind { Single, Plural }

// Compose positional placeholders only, so text such as "50% discount" is not a placeholder.
private val COMPOSE_PLACEHOLDER = Regex("""%\d+\$[sd]""")

internal fun placeholdersOf(value: String): List<String> {
    val matches = COMPOSE_PLACEHOLDER.findAll(value).map { it.value }.toList()
    return matches.sorted()
}
