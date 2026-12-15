package io.github.yildizib.mirrorline.client

import io.github.yildizib.mirrorline.client.account.application.AccountSecurity
import io.github.yildizib.mirrorline.client.account.application.Registration
import io.github.yildizib.mirrorline.client.account.application.SessionLifecycle
import io.github.yildizib.mirrorline.client.account.application.SignIn

class LocalAccountConnections(
    val registration: Registration,
    val signIn: SignIn,
    val session: SessionLifecycle,
    val security: AccountSecurity,
)
