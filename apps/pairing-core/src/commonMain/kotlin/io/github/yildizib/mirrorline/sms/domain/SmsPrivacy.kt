package io.github.yildizib.mirrorline.sms.domain

enum class SmsPrivacy {
    SenderAndContent,
    SenderOnly,
    NewSmsOnly,
    ;

    companion object {
        val Default = SenderOnly
    }
}
