package io.github.yildizib.mirrorline.contacts.domain

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class IdentityTest {
    private val photo = ContactPhoto("image/jpeg", 8, 8, byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 1))
    private val own = ContactCard("Ada Own", null)
    private val ownWithPhoto = ContactCard("Ada Own", photo)
    private val remote = ContactCard("Ada Remote", ContactPhoto("image/jpeg", 9, 9, photo.bytes))

    @Test
    fun mainContactWinsEvenWhenItHasNoPhoto() {
        val identity = resolveIdentity("+10000000001", own, remote)
        assertEquals("Ada Own", identity.name)
        assertNull(identity.photo)
        assertEquals(ownWithPhoto.photo, resolveIdentity("+10000000001", ownWithPhoto, remote).photo)
    }

    @Test
    fun sourceContactIsUsedWhenMainHasNone() {
        val identity = resolveIdentity("+10000000001", null, remote)
        assertEquals(Identity("+10000000001", "Ada Remote", remote.photo), identity)
    }

    @Test
    fun numberAloneRemainsWhenNobodyKnowsThePerson() {
        assertEquals(Identity("+10000000001", null, null), resolveIdentity("+10000000001", null, null))
        assertEquals(Identity(null, "Ada Remote", remote.photo), resolveIdentity(null, null, remote))
    }
}
