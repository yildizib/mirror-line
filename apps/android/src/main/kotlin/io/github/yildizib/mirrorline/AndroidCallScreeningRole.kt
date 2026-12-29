package io.github.yildizib.mirrorline

import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Android's call-screening role, used only so the Source can read an incoming number. [Available] means the
 * system offers the role and this app does not hold it; [NotHeld] is the answer after a request the user refused.
 */
internal enum class CallScreeningRoleState { Unsupported, Available, Held, NotHeld }

internal interface RoleSource {
    val sdk: Int

    fun isAvailable(): Boolean

    fun isHeld(): Boolean

    fun requestIntent(): Intent
}

internal class AndroidCallScreeningRole(
    private val roles: RoleSource,
) {
    fun status(): CallScreeningRoleState =
        when {
            roles.sdk < Build.VERSION_CODES.Q || !roles.isAvailable() -> CallScreeningRoleState.Unsupported
            roles.isHeld() -> CallScreeningRoleState.Held
            else -> CallScreeningRoleState.Available
        }

    /** The system prompt to launch for a result, or null when there is nothing to ask. */
    fun requestIntent(): Intent? = if (status() == CallScreeningRoleState.Available) roles.requestIntent() else null

    /** Reads the outcome of [requestIntent] from the system; whatever the result code said. */
    fun afterRequest(): CallScreeningRoleState =
        when (val now = status()) {
            CallScreeningRoleState.Available -> CallScreeningRoleState.NotHeld
            else -> now
        }

    companion object {
        fun of(context: Context): AndroidCallScreeningRole = AndroidCallScreeningRole(SystemRoles(context))
    }
}

private class SystemRoles(
    private val context: Context,
) : RoleSource {
    override val sdk: Int = Build.VERSION.SDK_INT

    // RoleManager exists from API 29; every other member checks sdk before it is touched.
    private val manager: RoleManager by lazy { context.getSystemService(RoleManager::class.java) }

    override fun isAvailable(): Boolean = manager.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING)

    override fun isHeld(): Boolean = manager.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)

    override fun requestIntent(): Intent = manager.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING)
}
