package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.client.pairing.application.PairingResult
import io.github.yildizib.mirrorline.client.pairing.application.SourceLink
import io.github.yildizib.mirrorline.pairing.domain.LinkStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.time.Instant

class LocalLinkLifecycleParseTest {
    @Test
    fun parsesValidUntilAsTheServerSendsIt() {
        val links = parsed(link(validUntil = "\"2026-03-16T10:00:00Z\""))

        assertEquals(Instant.parse("2026-03-16T10:00:00Z"), links.single().validUntil)
        assertEquals(LinkStatus.Suspended, links.single().status)
    }

    @Test
    fun missingValidUntilLeavesTheEndUnknownAndTheRestOfTheLinkUnchanged() {
        val link = parsed(link(validUntil = null)).single()

        assertNull(link.validUntil)
        assertEquals("challenge-1", link.challengeId)
        assertEquals(LinkStatus.Suspended, link.status)
        assertEquals(7L, link.lifecycleRevision)
    }

    @Test
    fun malformedValidUntilLeavesTheEndUnknownAndTheRestOfTheLinkUnchanged() {
        val link = parsed(link(validUntil = "\"not-a-time\"")).single()

        assertNull(link.validUntil)
        assertEquals(LinkStatus.Suspended, link.status)
    }

    @Test
    fun unknownFieldsFromANewerServerAreIgnoredByTheParser() {
        val body =
            """[{${common(LinkStatus.Active.name, "7")},"futureField":{"a":1},"validUntil":"2026-03-16T10:00:00Z"}]"""

        val result = sourceLinksFrom(body)

        assertTrue(result is PairingResult.Success)
        assertEquals(1, (result as PairingResult.Success).value.size)
    }

    @Test
    fun oldServerWithoutValidUntilStillParses() {
        val link = parsed("""[{${common(LinkStatus.Active.name, "7")}}]""").single()

        assertNull(link.validUntil)
        assertEquals(LinkStatus.Active, link.status)
    }

    @Test
    fun invalidJsonIsRejectedAsBefore() {
        assertTrue(sourceLinksFrom("not json") is PairingResult.Rejected)
    }

    private fun parsed(body: String): List<SourceLink> {
        val result = sourceLinksFrom(body)
        assertTrue(result is PairingResult.Success)
        return (result as PairingResult.Success).value
    }

    private fun link(validUntil: String?): String {
        val end = validUntil?.let { ""","validUntil":$it""" }.orEmpty()
        return """[{${common(LinkStatus.Suspended.name, "7")}$end}]"""
    }

    private fun common(
        status: String,
        lifecycle: String,
    ): String =
        """"challengeId":"challenge-1","sourceDeviceId":"device-1",""" +
            """"linkRevision":1,"status":"$status","lifecycleRevision":$lifecycle"""
}
