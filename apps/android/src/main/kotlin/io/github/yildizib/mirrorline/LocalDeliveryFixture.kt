package io.github.yildizib.mirrorline

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

internal class LocalDeliveryFixture(
    val queue: LocalDeliveryQueue = LocalDeliveryQueue(),
    val wake: Flow<Unit> = emptyFlow(),
)
