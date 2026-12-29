package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibility
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibilityResult
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL

class SourceEligibilityAdapterTest {
    @Test
    fun successBodyMatchesTheSharedContractAndIsKnown() {
        val golden = readContract()
        val json = JSONObject(golden)
        assertEquals(setOf("sourceLimit", "sourceCount", "eligible"), json.keys().asSequence().toSet())
        assertEquals(true, json.get("sourceLimit") is Int)
        assertEquals(true, json.get("sourceCount") is Int)
        assertEquals(true, json.get("eligible") is Boolean)
        val expected =
            SourceEligibilityResult.Known(
                SourceEligibility(json.getInt("sourceLimit"), json.getInt("sourceCount"), json.getBoolean("eligible")),
            )
        val fake = FakeEligibilityResponse(HttpURLConnection.HTTP_OK, golden)
        assertEquals(expected, eligibility(fake))
        assertEquals("Bearer $TOKEN", fake.requestHeaders["Authorization"])
    }

    @Test
    fun knownAnswerKeepsTheServerNumbersIncludingOverLimit() {
        val over = FakeEligibilityResponse(HttpURLConnection.HTTP_OK, body(sourceCount = "6", eligible = "false"))
        assertEquals(SourceEligibilityResult.Known(SourceEligibility(5, 6, false)), eligibility(over))
    }

    @Test
    fun notFoundMeansTheServerPredatesTheEndpoint() {
        assertEquals(SourceEligibilityResult.NotSupported, eligibility(FakeEligibilityResponse(404)))
    }

    @Test
    fun badRequestIsRejected() {
        assertEquals(SourceEligibilityResult.Rejected, eligibility(FakeEligibilityResponse(400)))
    }

    @Test
    fun rateLimitCarriesTheRetryAfterSeconds() {
        val result = eligibility(FakeEligibilityResponse(429, retryAfter = "42"))
        assertEquals(SourceEligibilityResult.RateLimited(42), result)
    }

    @Test
    fun rateLimitWithoutUsableRetryAfterIsUnavailable() {
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(429)))
        for (retryAfter in listOf("soon", "0")) {
            val response = FakeEligibilityResponse(429, retryAfter = retryAfter)
            assertEquals(SourceEligibilityResult.Unavailable, eligibility(response))
        }
    }

    @Test
    fun serverErrorsAreUnavailable() {
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(500)))
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(503)))
    }

    @Test
    fun offlineIsUnavailable() {
        val offline = FakeEligibilityResponse(failure = IOException("offline"))
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(offline))
    }

    @Test
    fun malformedJsonIsUnavailable() {
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, "not json")))
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, "[]")))
    }

    @Test
    fun missingFieldIsUnavailable() {
        val missing = """{"sourceLimit":5,"eligible":true}"""
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, missing)))
    }

    @Test
    fun negativeNumbersAreUnavailable() {
        val negative = body(sourceCount = "-1")
        val negativeLimit = body(sourceLimit = "-5")
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, negative)))
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, negativeLimit)))
    }

    @Test
    fun numbersBeyondIntAreUnavailable() {
        val tooLarge = body(sourceCount = "3000000000")
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, tooLarge)))
    }

    @Test
    fun decimalNumbersAndNonBooleanFlagAreUnavailable() {
        val decimal = body(sourceLimit = "5.5")
        val stringFlag = body(eligible = "\"true\"")
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, decimal)))
        assertEquals(SourceEligibilityResult.Unavailable, eligibility(FakeEligibilityResponse(200, stringFlag)))
    }

    private fun eligibility(response: FakeEligibilityResponse): SourceEligibilityResult =
        runBlocking { readSourceEligibility(TOKEN) { response } }

    private fun body(
        sourceLimit: String = "5",
        sourceCount: String = "2",
        eligible: String = "true",
    ): String = """{"sourceLimit":$sourceLimit,"sourceCount":$sourceCount,"eligible":$eligible}"""

    private fun readContract(): String =
        InstrumentationRegistry
            .getInstrumentation()
            .context.assets
            .open("pairing/source-eligibility-200.json")
            .bufferedReader()
            .use { it.readText() }

    private companion object {
        const val TOKEN = "test-access-token"
    }
}

private class FakeEligibilityResponse(
    private val status: Int = HttpURLConnection.HTTP_OK,
    private val body: String = "",
    private val retryAfter: String? = null,
    private val failure: IOException? = null,
) : HttpURLConnection(URL("http://localhost")) {
    val requestHeaders = mutableMapOf<String, String>()

    override fun connect() = Unit

    override fun disconnect() = Unit

    override fun usingProxy(): Boolean = false

    override fun setRequestProperty(
        key: String,
        value: String,
    ) {
        requestHeaders[key] = value
    }

    override fun getResponseCode(): Int {
        failure?.let { throw it }
        return status
    }

    override fun getInputStream(): InputStream = body.byteInputStream()

    override fun getHeaderField(name: String): String? = if (name == "Retry-After") retryAfter else null
}
