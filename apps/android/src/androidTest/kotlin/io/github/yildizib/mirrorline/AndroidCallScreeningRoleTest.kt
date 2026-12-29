package io.github.yildizib.mirrorline

import android.content.Intent
import android.os.Build
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class AndroidCallScreeningRoleTest {
    private class FakeRoles(
        override val sdk: Int = Build.VERSION_CODES.Q,
        var available: Boolean = true,
        var held: Boolean = false,
    ) : RoleSource {
        val intent = Intent("fixture.request")

        override fun isAvailable() = available

        override fun isHeld() = held

        override fun requestIntent() = intent
    }

    @Test
    fun androidBeforeTheRoleExistsIsUnsupported() {
        val role = AndroidCallScreeningRole(FakeRoles(sdk = Build.VERSION_CODES.P))
        assertEquals(CallScreeningRoleState.Unsupported, role.status())
        assertNull(role.requestIntent())
    }

    @Test
    fun unavailableRoleIsUnsupported() {
        val role = AndroidCallScreeningRole(FakeRoles(available = false))
        assertEquals(CallScreeningRoleState.Unsupported, role.status())
        assertNull(role.requestIntent())
    }

    @Test
    fun availableRoleCanBeRequested() {
        val roles = FakeRoles()
        val role = AndroidCallScreeningRole(roles)
        assertEquals(CallScreeningRoleState.Available, role.status())
        assertEquals(roles.intent, role.requestIntent())
    }

    @Test
    fun heldRoleIsReportedAndNeedsNoRequest() {
        val role = AndroidCallScreeningRole(FakeRoles(held = true))
        assertEquals(CallScreeningRoleState.Held, role.status())
        assertNull(role.requestIntent())
    }

    @Test
    fun grantedRequestIsHeld() {
        val roles = FakeRoles()
        val role = AndroidCallScreeningRole(roles)
        roles.held = true
        assertEquals(CallScreeningRoleState.Held, role.afterRequest())
    }

    @Test
    fun refusedRequestIsNotHeld() {
        val role = AndroidCallScreeningRole(FakeRoles())
        assertEquals(CallScreeningRoleState.NotHeld, role.afterRequest())
    }

    @Test
    fun okResultWithoutTheRoleIsNotHeld() {
        val role = AndroidCallScreeningRole(FakeRoles())
        assertEquals(CallScreeningRoleState.NotHeld, role.afterRequest())
    }

    @Test
    fun resultOnAnUnsupportedSystemStaysUnsupported() {
        val role = AndroidCallScreeningRole(FakeRoles(available = false))
        assertEquals(CallScreeningRoleState.Unsupported, role.afterRequest())
    }

    @Test
    fun theSystemAdapterReadsTheRealRoleManager() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val role = AndroidCallScreeningRole.of(context)
        assertNotNull(role.status())
        assertEquals(role.status() == CallScreeningRoleState.Available, role.requestIntent() != null)
    }
}
