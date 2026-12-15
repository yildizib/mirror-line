package io.github.yildizib.mirrorline

import androidx.test.platform.app.InstrumentationRegistry
import io.github.yildizib.mirrorline.notifications.domain.NotificationApp
import io.github.yildizib.mirrorline.notifications.domain.NotificationAppGrant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

class AndroidNotificationGrantsTest {
    @Test
    fun grantsArePersistedOnlyForTheOriginalScopeAndViewRevocationDropsReply() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val scope = NotificationGrantScope(UUID.randomUUID().toString(), 1, 1)
        val app = NotificationApp("example.messages")
        val none = NotificationAppGrant()
        val allowed = NotificationAppGrant(view = true, reply = true)
        val store = AndroidNotificationGrants(context)
        try {
            assertEquals(none, store.read(scope, app))
            assertTrue(store.save(scope, app, allowed))

            val reopened = AndroidNotificationGrants(context)
            assertEquals(allowed, reopened.read(scope, app))
            assertEquals(none, reopened.read(scope, NotificationApp("example.other")))
            assertEquals(none, reopened.read(scope.copy(consentRevision = 2), app))
            assertEquals(none, reopened.read(scope.copy(lifecycleRevision = 2), app))

            assertTrue(reopened.save(scope, app, none))
            val viewOnly = NotificationAppGrant(view = true)
            assertTrue(reopened.save(scope, app, viewOnly))
            assertEquals(viewOnly, store.read(scope, app))
        } finally {
            assertTrue(store.save(scope, app, none))
        }
    }
}
