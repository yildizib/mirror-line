package io.github.yildizib.mirrorline

import io.github.yildizib.mirrorline.contacts.domain.ContactCard
import io.github.yildizib.mirrorline.contacts.domain.ContactPhoto
import org.json.JSONException
import org.json.JSONObject
import kotlin.io.encoding.Base64

// Base64 of the largest accepted photo, so an oversized string is never decoded.
private const val MAX_PHOTO_TEXT = (ContactPhoto.MAX_BYTES + 2) / 3 * 4

/** The optional `contact` object of SMS and call events. It is lenient: whatever is bad is dropped. */
internal object ContactJson {
    fun encode(card: ContactCard): JSONObject {
        val json = JSONObject().put("name", card.name)
        card.photo?.let {
            json.put(
                "photo",
                JSONObject()
                    .put("mime", it.mimeType)
                    .put("width", it.width)
                    .put("height", it.height)
                    .put("data", Base64.encode(it.bytes)),
            )
        }
        return json
    }

    /** Returns null when [json] holds no usable name; a bad photo only loses the photo. */
    fun decode(json: JSONObject): ContactCard? {
        val name = (json.opt("name") as? String)?.let(ContactCard::cleanName) ?: return null
        return ContactCard(name, (json.opt("photo") as? JSONObject)?.let(::photo))
    }

    private fun photo(json: JSONObject): ContactPhoto? =
        try {
            val data = json.getString("data")
            require(data.length <= MAX_PHOTO_TEXT)
            val mime = json.getString("mime")
            ContactPhoto.orNull(mime, json.getInt("width"), json.getInt("height"), Base64.decode(data))
        } catch (_: JSONException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
}

internal fun JSONObject.contact(): ContactCard? = (opt("contact") as? JSONObject)?.let(ContactJson::decode)

internal fun JSONObject.putContact(card: ContactCard?) = apply { card?.let { put("contact", ContactJson.encode(it)) } }
