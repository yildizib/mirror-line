package io.github.yildizib.mirrorline

import android.content.pm.ApplicationInfo
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import io.github.yildizib.mirrorline.client.MirrorLineApp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val demoEnabled = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val localRegistration =
            if (demoEnabled && intent.getBooleanExtra("local_registration", false)) LocalRegistrationApi() else null
        setContent { MirrorLineApp(demoEnabled = demoEnabled, localRegistration = localRegistration) }
    }
}
