package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibility
import io.github.yildizib.mirrorline.client.pairing.application.SourceEligibilityResult
import org.json.JSONException
import org.json.JSONObject
import java.net.HttpURLConnection

private const val HTTP_NOT_FOUND = 404
private const val HTTP_TOO_MANY_REQUESTS = 429

// A 404 means the server predates this endpoint; callers must treat the quota as unknown.
internal suspend fun readSourceEligibility(
    accessToken: String,
    open: (String) -> HttpURLConnection = ::openLocalApi,
): SourceEligibilityResult =
    sendLocalRequest<SourceEligibilityResult>(
        "/pairing/eligibility",
        SourceEligibilityResult.Unavailable,
        ApiRequest("GET", accessToken),
        open,
    ) { response ->
        when (response.responseCode) {
            HttpURLConnection.HTTP_OK -> eligibilityBody(response)
            HttpURLConnection.HTTP_BAD_REQUEST -> SourceEligibilityResult.Rejected
            HTTP_NOT_FOUND -> SourceEligibilityResult.NotSupported
            HTTP_TOO_MANY_REQUESTS -> retryAfter(response)
            else -> SourceEligibilityResult.Unavailable
        }
    }

private fun eligibilityBody(response: HttpURLConnection): SourceEligibilityResult =
    try {
        val json = JSONObject(response.inputStream.bufferedReader().use { it.readText() })
        SourceEligibilityResult.Known(json.eligibility())
    } catch (_: JSONException) {
        SourceEligibilityResult.Unavailable
    }

private fun JSONObject.eligibility(): SourceEligibility =
    SourceEligibility(
        sourceLimit = count("sourceLimit"),
        sourceCount = count("sourceCount"),
        eligible = flag("eligible"),
    )

// Only whole, non-negative numbers that fit an Int are accepted. Decimals are malformed.
private fun JSONObject.count(name: String): Int {
    val value =
        when (val raw = get(name)) {
            is Int -> raw.toLong()
            is Long -> raw
            else -> throw JSONException("$name is not a whole number")
        }
    if (value !in 0..Int.MAX_VALUE) throw JSONException("$name is out of range")
    return value.toInt()
}

private fun JSONObject.flag(name: String): Boolean {
    val value = get(name) as? Boolean
    return value ?: throw JSONException("$name is not a boolean")
}

private fun retryAfter(response: HttpURLConnection): SourceEligibilityResult {
    val seconds = response.getHeaderField("Retry-After")?.toIntOrNull()?.takeIf { it > 0 }
    return seconds?.let(SourceEligibilityResult::RateLimited) ?: SourceEligibilityResult.Unavailable
}
