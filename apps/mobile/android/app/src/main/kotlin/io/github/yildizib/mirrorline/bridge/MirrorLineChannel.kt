package io.github.yildizib.mirrorline.bridge

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telecom.TelecomManager
import android.telephony.SmsManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.github.yildizib.mirrorline.lifecycle.OemAutoStart
import io.github.yildizib.mirrorline.notifications.InstalledAppsResolver
import io.github.yildizib.mirrorline.notifications.MirrorLineNotificationListener
import io.github.yildizib.mirrorline.runtime.MirrorLineEngine
import io.github.yildizib.mirrorline.runtime.MirrorLineService
import io.github.yildizib.mirrorline.runtime.ProcessSmsReceiver
import io.github.yildizib.mirrorline.telephony.ContactResolver
import java.lang.ref.WeakReference
import java.net.Inet4Address

/**
 * Owns the "io.github.yildizib.mirrorline/telephony" MethodChannel and its
 * handler, wired to the shared engine (see MirrorLineEngine) instead of to
 * any single Activity instance.
 *
 * Previously this lived entirely inside MainActivity, which meant native
 * call/SMS events (and Dart's ability to start/stop the foreground
 * service) silently stopped working whenever the process was restarted
 * without the user reopening the app -- e.g. Android restarting a killed
 * foreground service via START_STICKY. Almost everything here only needs
 * a Context, not a live Activity; the one exception (requesting runtime
 * permissions) is routed through whichever MainActivity is currently
 * resumed, if any.
 */
object MirrorLineChannel {
    const val CHANNEL_NAME = "io.github.yildizib.mirrorline/telephony"
    const val TELEPHONY_PERMISSIONS_REQUEST_CODE = 1001

    var channel: MethodChannel? = null
        private set

    private val smsSession = SmsEngineSession(ProcessSmsReceiver::stopServer)
    private var attachedEngine: FlutterEngine? = null

    private var activityRef: WeakReference<MainActivity>? = null

    private var connectivityManager: ConnectivityManager? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var lastReportedIp: String? = null
    // Set when the default network is lost (e.g. an AP roam with a brief
    // full disconnect, or a router reboot on the same subnet). Lets the
    // next "back online" check report a change even if the IP came back
    // identical -- without this the Dart side would wait out the full 90s
    // heartbeat timeout before re-discovering the peer, the "2 minutes of
    // silence" this callback exists to avoid.
    private var wasOffline = false
    private val networkHandler = Handler(Looper.getMainLooper())
    private var pendingNetworkChange: Runnable? = null

    // Android can fire several onLinkPropertiesChanged callbacks in quick
    // succession for one real network transition (address assigned, then
    // DNS servers updated, etc.) -- this coalesces them into one Dart event.
    private const val NETWORK_CHANGE_DEBOUNCE_MS = 300L

    private val requiredPermissions = buildList {
        add(Manifest.permission.READ_PHONE_STATE)
        add(Manifest.permission.READ_CALL_LOG)
        add(Manifest.permission.ANSWER_PHONE_CALLS)
        add(Manifest.permission.RECEIVE_SMS)
        add(Manifest.permission.SEND_SMS)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            add(Manifest.permission.FOREGROUND_SERVICE_PHONE_CALL)
        }
    }.toTypedArray()

    fun setActivity(activity: MainActivity?) {
        activityRef = if (activity != null) WeakReference(activity) else null
    }

    fun attach(context: Context, engine: FlutterEngine) {
        if (attachedEngine === engine) return
        smsSession.attach(engine)
        channel?.setMethodCallHandler(null)
        attachedEngine = engine
        engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
            override fun onPreEngineRestart() {
                smsSession.restart(engine)
            }

            override fun onEngineWillDestroy() {
                MirrorLineEngine.evictIfCurrent(engine)
                if (attachedEngine !== engine) return
                smsSession.detach(engine)
                channel?.setMethodCallHandler(null)
                channel = null
                attachedEngine = null
            }
        })
        val appContext = context.applicationContext
        val smsGeneration = smsSession.generation()
        val methodChannel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        channel = methodChannel

        methodChannel.setMethodCallHandler { call, result ->
            if (!smsSession.isCurrent(engine)) {
                result.error("ENGINE_DETACHED", "Flutter engine detached", null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "startListening", "startService" -> {
                    ensureAndStart(appContext)
                    result.success(null)
                }
                "stopListening", "stopService" -> {
                    stopMirrorService(appContext)
                    result.success(null)
                }
                "startForegroundSmsIngress" -> {
                    val epoch = call.argument<String>("epoch")
                    if (epoch.isNullOrBlank()) {
                        result.error("INVALID_EPOCH", "SMS ingress epoch required", null)
                    } else if (ContextCompat.checkSelfPermission(appContext, Manifest.permission.RECEIVE_SMS) != PackageManager.PERMISSION_GRANTED) {
                        result.error("SMS_PERMISSION_DENIED", "SMS permission unavailable", null)
                    } else {
                        try {
                            val started = smsSession.start(engine, smsGeneration, epoch) {
                                ProcessSmsReceiver.startServer(appContext, epoch)
                            }
                            if (started) {
                                result.success(true)
                            } else {
                                result.error("SMS_ENGINE_RESTARTED", "SMS ingress unavailable after engine restart", null)
                            }
                        } catch (_: Exception) {
                            result.error("SMS_INGRESS_UNAVAILABLE", "SMS receiver unavailable", null)
                        }
                    }
                }
                "stopForegroundSmsIngress" -> {
                    val epoch = call.argument<String>("epoch")
                    if (epoch.isNullOrBlank()) {
                        result.error("INVALID_EPOCH", "SMS ingress epoch required", null)
                    } else {
                        ProcessSmsReceiver.stopServer(epoch)
                        smsSession.stopped(engine, epoch)
                        result.success(null)
                    }
                }
                "rejectCall" -> result.success(rejectCall(appContext))
                "sendSms" -> {
                    val address = call.argument<String>("address") ?: ""
                    val body = call.argument<String>("body") ?: ""
                    try {
                        sendSms(appContext, address, body)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("SMS_SEND_FAILED", e.message, null)
                    }
                }
                "getLocalIp" -> result.success(getLocalIp(appContext))
                "isNotificationListenerEnabled" -> result.success(isNotificationListenerEnabled(appContext))
                "openNotificationListenerSettings" -> {
                    try {
                        openNotificationListenerSettings(appContext)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_OPEN_FAILED", e.message, null)
                    }
                }
                "hasKnownAutoStartSettings" -> result.success(OemAutoStart.hasKnownScreen())
                "openAutoStartSettings" -> {
                    result.success(OemAutoStart.open(appContext))
                }
                "hasKnownBatterySaverSettings" -> result.success(OemAutoStart.hasKnownBatterySaverScreen())
                "openBatterySaverSettings" -> {
                    result.success(OemAutoStart.openBatterySaver(appContext))
                }
                "resolveContactName" -> {
                    val number = call.argument<String>("number") ?: ""
                    result.success(ContactResolver.resolveName(appContext, number))
                }
                "getInstalledApps" -> result.success(InstalledAppsResolver.list(appContext))
                "getAppIcon" -> {
                    val packageName = call.argument<String>("packageName") ?: ""
                    result.success(InstalledAppsResolver.iconBytes(appContext, packageName))
                }
                else -> result.notImplemented()
            }
        }

        registerNetworkCallback(appContext)
    }

    /**
     * Detects network changes that connectivity-type monitoring on the Dart
     * side (see ConnectivityService) can't see -- e.g. roaming from one WiFi
     * network to another, where the transport stays "wifi" throughout but
     * the IP/subnet changes. onLinkPropertiesChanged fires on exactly that.
     *
     * Registered once, role-agnostically, from attach() rather than tied to
     * MirrorLineService's lifecycle: that service only ever runs on the
     * 'source' device, but it's 'main' that dials out and most needs to
     * react quickly to having roamed (see ConnectionNotifier._maybeRunFallbackScan,
     * "only Main ever dials out"). attach() runs for both roles whenever the
     * shared, process-lifetime FlutterEngine is created, and -- like the
     * channel itself -- is never torn down for the life of the process, so
     * the callback's lifetime matches.
     */
    private fun registerNetworkCallback(context: Context) {
        if (networkCallback != null) return
        try {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            connectivityManager = cm
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onLinkPropertiesChanged(network: Network, linkProperties: LinkProperties) {
                    scheduleNetworkChangeCheck(context)
                }

                override fun onAvailable(network: Network) {
                    scheduleNetworkChangeCheck(context)
                }

                override fun onLost(network: Network) {
                    wasOffline = true
                    scheduleNetworkChangeCheck(context)
                }
            }
            networkCallback = callback
            cm.registerDefaultNetworkCallback(callback)
        } catch (_: Exception) {
            // Best-effort: if this fails, the app falls back to the
            // slower connectivity-type-change + heartbeat-timeout path.
        }
    }

    // NetworkCallback methods don't run on the main thread unless an
    // Executor/Handler is passed to registerDefaultNetworkCallback -- same
    // reason MirrorLineService.enrichFromCallLogThenNotify posts back
    // through a Handler(Looper.getMainLooper()) before touching the
    // MethodChannel.
    private fun scheduleNetworkChangeCheck(context: Context) {
        pendingNetworkChange?.let { networkHandler.removeCallbacks(it) }
        val check = Runnable {
            val ip = getLocalIp(context)
            // Native-side dedup: only notify Dart when the IP actually
            // changed, so a flapping link doesn't spam the channel. The one
            // exception is recovering from a full link loss (wasOffline):
            // the Dart side must re-discover the peer even when the address
            // came back identical, or it would sit silent until the 90s
            // heartbeat timeout fires.
            if (ip != null && (ip != lastReportedIp || wasOffline)) {
                lastReportedIp = ip
                wasOffline = false
                try {
                    channel?.invokeMethod("onNetworkChanged", mapOf("localIp" to ip))
                } catch (_: Exception) {
                }
            }
        }
        pendingNetworkChange = check
        networkHandler.postDelayed(check, NETWORK_CHANGE_DEBOUNCE_MS)
    }

    /** Called by MainActivity.onRequestPermissionsResult once granted. */
    fun onPermissionsGranted() {
        activityRef?.get()?.let { startMirrorService(it) }
    }

    fun hasAllPermissions(context: Context): Boolean = requiredPermissions.all {
        ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
    }

    private fun ensureAndStart(context: Context) {
        if (hasAllPermissions(context)) {
            startMirrorService(context)
            return
        }
    }

    private fun startMirrorService(context: Context) {
        val intent = Intent(context, MirrorLineService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(intent)
        } else {
            context.startService(intent)
        }
    }

    private fun stopMirrorService(context: Context) {
        context.stopService(Intent(context, MirrorLineService::class.java))
    }

    private fun sendSms(context: Context, address: String, body: String) {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.SEND_SMS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            throw SecurityException("SEND_SMS permission not granted")
        }
        if (address.isEmpty()) {
            throw IllegalArgumentException("Recipient address is empty")
        }

        val smsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }

        val parts = smsManager.divideMessage(body)
        if (parts != null && parts.size > 1) {
            smsManager.sendMultipartTextMessage(address, null, parts, null, null)
        } else {
            smsManager.sendTextMessage(address, null, body, null, null)
        }
    }

    private fun rejectCall(context: Context): Boolean {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.ANSWER_PHONE_CALLS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }
        return try {
            val telecomManager = context.getSystemService(TelecomManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                telecomManager.endCall()
            } else {
                rejectCallViaReflection(context)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun rejectCallViaReflection(context: Context): Boolean {
        return try {
            val telephonyService = context.getSystemService(Context.TELEPHONY_SERVICE)
            val getITelephony = telephonyService.javaClass.getMethod("getITelephony")
            getITelephony.isAccessible = true
            val telephony = getITelephony.invoke(telephonyService)
            telephony.javaClass.getMethod("endCall").invoke(telephony)
            true
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Returns the IPv4 address of the active LAN network.
     *
     * Prefers the WiFi network (so a simultaneously active mobile data
     * connection does not yield a carrier IP). Falls back to the active
     * network's link properties. Uses ConnectivityManager/LinkProperties,
     * which is the reliable way to get the real address on Android
     * (dart:io's NetworkInterface.list is unreliable here).
     */
    private fun getLocalIp(context: Context): String? {
        return try {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

            fun ipOf(props: android.net.LinkProperties?): String? =
                props?.linkAddresses
                    ?.mapNotNull { it.address }
                    ?.filter { it is Inet4Address && !it.isLoopbackAddress }
                    ?.map { it.hostAddress }
                    ?.firstOrNull()

            // 1) Prefer a validated WiFi network.
            cm.allNetworks.forEach { network ->
                val caps = cm.getNetworkCapabilities(network) ?: return@forEach
                if (caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) &&
                    caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED)
                ) {
                    val ip = ipOf(cm.getLinkProperties(network))
                    if (ip != null) return ip
                }
            }

            // 2) Fall back to the active network.
            ipOf(cm.getLinkProperties(cm.activeNetwork ?: return null))
        } catch (e: Exception) {
            null
        }
    }

    private fun isNotificationListenerEnabled(context: Context): Boolean {
        val flat = android.provider.Settings.Secure.getString(
            context.contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        val componentName = android.content.ComponentName(context, MirrorLineNotificationListener::class.java)
        val expected = componentName.flattenToString()
        return flat.split(":").any { it == expected }
    }

    private fun openNotificationListenerSettings(context: Context) {
        val intent = Intent(android.provider.Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }
}
