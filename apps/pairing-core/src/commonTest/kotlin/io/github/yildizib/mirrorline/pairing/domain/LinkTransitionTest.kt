package io.github.yildizib.mirrorline.pairing.domain

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LinkTransitionTest {
    @Test
    fun onlyPrimaryCanSuspendOrResumeAndRemovalIsPermanent() {
        val suspend = LinkTransition(LinkStatus.Suspended, 1, DeviceRole.Primary)
        assertTrue(suspend.follows(LinkStatus.Active, 0))
        assertFalse(suspend.copy(actor = DeviceRole.Source).follows(LinkStatus.Active, 0))
        assertFalse(suspend.copy(actor = DeviceRole.Companion).follows(LinkStatus.Active, 0))
        val resume = LinkTransition(LinkStatus.Active, 2, DeviceRole.Primary)
        assertTrue(resume.follows(LinkStatus.Suspended, 1))
        assertFalse(resume.follows(LinkStatus.Removed, 1))
        assertFalse(resume.follows(LinkStatus.Suspended, 0))
        assertFalse(resume.follows(LinkStatus.Suspended, 2))
        assertTrue(LinkTransition(LinkStatus.Removed, 2, DeviceRole.Source).follows(LinkStatus.Suspended, 1))
    }

    @Test
    fun proofBindsRoleLinkAndRevision() {
        val remove = LinkTransition(LinkStatus.Removed, 2, DeviceRole.Primary)
        val bytes = PairingEncoding.linkTransition("offer", "source", 1, remove)
        assertFalse(bytes.contentEquals(PairingEncoding.linkTransition("offer", "source", 2, remove)))
        assertFalse(bytes.contentEquals(PairingEncoding.linkTransition("offer", "other", 1, remove)))
        val older = remove.copy(revision = 1)
        assertFalse(bytes.contentEquals(PairingEncoding.linkTransition("offer", "source", 1, older)))
    }
}
