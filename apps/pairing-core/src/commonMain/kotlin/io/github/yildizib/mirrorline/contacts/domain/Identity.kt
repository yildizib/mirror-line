package io.github.yildizib.mirrorline.contacts.domain

/** Who to show for one number. A missing name means "show the number". */
data class Identity(
    val number: String?,
    val name: String?,
    val photo: ContactPhoto?,
)

/**
 * The Main's own contact wins, with its own photo or none, so one person's name is never shown beside another
 * phone's picture. Without one, the Source's card is used. The number is the only identity.
 */
fun resolveIdentity(
    number: String?,
    mainContact: ContactCard?,
    sourceContact: ContactCard?,
): Identity {
    val card = mainContact ?: sourceContact
    return Identity(number, card?.name, card?.photo)
}
