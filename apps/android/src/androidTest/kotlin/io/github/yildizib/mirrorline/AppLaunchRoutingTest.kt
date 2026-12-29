package io.github.yildizib.mirrorline

import androidx.activity.compose.setContent
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.test.core.app.ActivityScenario
import io.github.yildizib.mirrorline.client.AppLaunch
import io.github.yildizib.mirrorline.client.MirrorLineApp
import org.junit.Rule
import org.junit.Test

// MainActivity only hosts a compose root here; the test replaces its content with the launch under test.
class AppLaunchRoutingTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    @Test
    fun unavailableShowsTheUnavailableText() {
        show(AppLaunch.Unavailable)
        compose.onNodeWithText("Account sign-in is not available in this build.").assertIsDisplayed()
    }

    @Test
    fun demoShowsTheDemoAccount() {
        show(AppLaunch.Demo)
        compose.onNodeWithText("Demo · Test data only").assertIsDisplayed()
    }

    private fun show(launch: AppLaunch) {
        ActivityScenario.launch(MainActivity::class.java).onActivity { it.setContent { MirrorLineApp(launch) } }
    }
}
