package io.github.yildizib.mirrorline.pairing.domain

object ManualPairingCode {
    const val ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
    const val LENGTH = 8
    private const val GROUP_LENGTH = 4

    fun normalize(input: String): String? {
        val text = input.trim()
        if (text.length !in LENGTH..(LENGTH + 1) || text.any { it > '\u007f' }) return null
        val compact =
            if (text.length == LENGTH + 1 && text[GROUP_LENGTH] == '-') {
                text.removeRange(GROUP_LENGTH, GROUP_LENGTH + 1)
            } else {
                text
            }
        return compact.uppercase().takeIf { it.length == LENGTH && it.all(ALPHABET::contains) }
    }

    fun display(code: String): String = "${code.take(GROUP_LENGTH)}-${code.drop(GROUP_LENGTH)}"
}
