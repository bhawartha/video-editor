package com.vidio.editor.vidio_editor.vpn

import android.app.Activity
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.VpnService
import android.os.Handler
import android.os.Looper
import com.wireguard.android.backend.GoBackend
import com.wireguard.android.backend.Tunnel
import com.wireguard.config.Config
import com.wireguard.crypto.KeyPair
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.lang.ref.WeakReference
import java.util.concurrent.Executors

/**
 * Isolated WireGuard VPN native bridge built atop Android VpnService + WireGuard GoBackend.
 * Completely independent from Vidio Editor media/rendering pipelines.
 */
object WireGuardVpnBridge {
    private const val METHOD_CHANNEL = "com.vidio.editor/vpn"
    private const val EVENT_CHANNEL = "com.vidio.editor/vpn_state"
    private const val TUNNEL_NAME = "vidio_wg0"
    const val REQ_VPN_PERMISSION = 4901

    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()

    private var activityRef: WeakReference<Activity>? = null
    private var appContext: Context? = null
    private var goBackend: GoBackend? = null
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    private val wgTunnel = object : Tunnel {
        override fun getName(): String = TUNNEL_NAME

        override fun onStateChange(newState: Tunnel.State) {
            emitEvent(
                mapOf(
                    "type" to "stateChanged",
                    "state" to mapTunnelState(newState)
                )
            )
        }
    }

    fun attach(activity: Activity, flutterEngine: FlutterEngine) {
        activityRef = WeakReference(activity)
        appContext = activity.applicationContext

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prepareVpn" -> handlePrepareVpn(result)
                    "connect" -> {
                        val configText = call.argument<String>("configText")
                        if (configText.isNullOrBlank()) {
                            result.error("INVALID_CONFIG", "WireGuard configuration text is empty.", null)
                        } else {
                            handleConnect(configText, result)
                        }
                    }
                    "disconnect" -> handleDisconnect(result)
                    "getState" -> handleGetState(result)
                    "getStats" -> handleGetStats(result)
                    "generateKeyPair" -> handleGenerateKeyPair(result)
                    "validateConfig" -> {
                        val configText = call.argument<String>("configText") ?: ""
                        handleValidateConfig(configText, result)
                    }
                    "getPackageName" -> result.success(appContext?.packageName ?: "")
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    registerNetworkMonitor()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterNetworkMonitor()
                    eventSink = null
                }
            })
    }

    fun detach() {
        unregisterNetworkMonitor()
        pendingPermissionResult = null
        activityRef = null
    }

    fun handleActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQ_VPN_PERMISSION) return false
        val cb = pendingPermissionResult
        pendingPermissionResult = null
        cb?.success(resultCode == Activity.RESULT_OK)
        return true
    }

    @Synchronized
    private fun ensureBackend(): GoBackend? {
        val ctx = appContext ?: return null
        if (goBackend == null) {
            goBackend = GoBackend(ctx)
        }
        return goBackend
    }

    private fun handlePrepareVpn(result: MethodChannel.Result) {
        val activity = activityRef?.get()
        if (activity == null) {
            result.error("NO_ACTIVITY", "Activity unavailable for VPN permission.", null)
            return
        }
        try {
            val prepIntent = VpnService.prepare(activity)
            if (prepIntent == null) {
                result.success(true)
            } else {
                pendingPermissionResult?.success(false)
                pendingPermissionResult = result
                activity.startActivityForResult(prepIntent, REQ_VPN_PERMISSION)
            }
        } catch (e: Exception) {
            result.error("PREPARE_FAILED", e.message ?: "Could not prepare VpnService.", null)
        }
    }

    private fun handleConnect(configText: String, result: MethodChannel.Result) {
        val act = activityRef?.get() ?: appContext
        if (act == null) {
            result.error("NO_CONTEXT", "Android context unavailable.", null)
            return
        }

        // Verify Android VpnService consent is granted before starting tunnel
        val prepIntent = VpnService.prepare(act)
        if (prepIntent != null) {
            result.error("PERMISSION_REQUIRED", "Android VPN permission not granted.", null)
            return
        }

        val backend = ensureBackend()
        if (backend == null) {
            result.error("BACKEND_INIT_FAILED", "Could not initialize WireGuard GoBackend.", null)
            return
        }

        worker.execute {
            try {
                val parsed = Config.parse(ByteArrayInputStream(configText.toByteArray(Charsets.UTF_8)))
                if (parsed.peers.isEmpty()) {
                    throw IllegalArgumentException("WireGuard config has no [Peer] section.")
                }
                backend.setState(wgTunnel, Tunnel.State.UP, parsed)
                val finalState = backend.getState(wgTunnel)
                mainHandler.post { result.success(mapTunnelState(finalState)) }
            } catch (e: Exception) {
                try {
                    backend.setState(wgTunnel, Tunnel.State.DOWN, null)
                } catch (_: Exception) {
                }
                mainHandler.post {
                    result.error(
                        "CONNECT_FAILED",
                        e.message ?: "Failed to establish WireGuard tunnel.",
                        null
                    )
                }
            }
        }
    }

    private fun handleDisconnect(result: MethodChannel.Result) {
        val backend = goBackend
        if (backend == null) {
            result.success("disconnected")
            return
        }
        worker.execute {
            try {
                if (backend.runningTunnelNames.contains(TUNNEL_NAME) ||
                    backend.getState(wgTunnel) != Tunnel.State.DOWN
                ) {
                    backend.setState(wgTunnel, Tunnel.State.DOWN, null)
                }
                mainHandler.post { result.success("disconnected") }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("DISCONNECT_FAILED", e.message ?: "Disconnect failed.", null)
                }
            }
        }
    }

    private fun handleGetState(result: MethodChannel.Result) {
        val backend = goBackend
        if (backend == null) {
            result.success("disconnected")
            return
        }
        worker.execute {
            try {
                val isRunning = backend.runningTunnelNames.contains(TUNNEL_NAME)
                val stateStr = if (isRunning) mapTunnelState(backend.getState(wgTunnel)) else "disconnected"
                mainHandler.post { result.success(stateStr) }
            } catch (_: Exception) {
                mainHandler.post { result.success("disconnected") }
            }
        }
    }

    private fun handleGetStats(result: MethodChannel.Result) {
        val backend = goBackend
        if (backend == null) {
            result.success(emptyStatsMap())
            return
        }
        worker.execute {
            try {
                val isRunning = backend.runningTunnelNames.contains(TUNNEL_NAME)
                if (!isRunning) {
                    mainHandler.post { result.success(emptyStatsMap()) }
                    return@execute
                }
                val stats = backend.getStatistics(wgTunnel)
                val rx = stats.totalRx()
                val tx = stats.totalTx()
                var latestHandshake = 0L
                for (peerKey in stats.peers()) {
                    val ps = stats.peer(peerKey) ?: continue
                    val hs = ps.latestHandshakeEpochMillis()
                    if (hs > latestHandshake) {
                        latestHandshake = hs
                    }
                }
                val out = mapOf(
                    "state" to mapTunnelState(backend.getState(wgTunnel)),
                    "rxBytes" to rx,
                    "txBytes" to tx,
                    "latestHandshakeMs" to latestHandshake,
                    "hasPhysicalInternet" to hasUnderlyingInternet()
                )
                mainHandler.post { result.success(out) }
            } catch (_: Exception) {
                mainHandler.post { result.success(emptyStatsMap()) }
            }
        }
    }

    private fun handleGenerateKeyPair(result: MethodChannel.Result) {
        try {
            val pair = KeyPair()
            result.success(
                mapOf(
                    "privateKey" to pair.privateKey.toBase64(),
                    "publicKey" to pair.publicKey.toBase64()
                )
            )
        } catch (e: Exception) {
            result.error("KEYGEN_FAILED", e.message ?: "Failed generating WireGuard keys.", null)
        }
    }

    private fun handleValidateConfig(configText: String, result: MethodChannel.Result) {
        try {
            val parsed = Config.parse(ByteArrayInputStream(configText.toByteArray(Charsets.UTF_8)))
            val peer = parsed.peers.firstOrNull()
            result.success(
                mapOf(
                    "valid" to true,
                    "endpoint" to (peer?.endpoint?.orElse(null)?.toString() ?: ""),
                    "publicKey" to (peer?.publicKey?.toBase64() ?: ""),
                    "addressCount" to parsed.`interface`.addresses.size,
                    "dnsCount" to parsed.`interface`.dnsServers.size
                )
            )
        } catch (e: Exception) {
            result.success(
                mapOf(
                    "valid" to false,
                    "error" to (e.message ?: "Invalid WireGuard configuration.")
                )
            )
        }
    }

    private fun registerNetworkMonitor() {
        val ctx = appContext ?: return
        if (networkCallback != null) return
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                emitEvent(
                    mapOf(
                        "type" to "networkChanged",
                        "hasPhysicalInternet" to hasUnderlyingInternet()
                    )
                )
            }

            override fun onLost(network: Network) {
                emitEvent(
                    mapOf(
                        "type" to "networkLost",
                        "hasPhysicalInternet" to hasUnderlyingInternet()
                    )
                )
            }
        }
        try {
            cm.registerDefaultNetworkCallback(cb)
            networkCallback = cb
        } catch (_: Exception) {
        }
    }

    private fun unregisterNetworkMonitor() {
        val ctx = appContext ?: return
        val cb = networkCallback ?: return
        networkCallback = null
        try {
            val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            cm?.unregisterNetworkCallback(cb)
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun hasUnderlyingInternet(): Boolean {
        val ctx = appContext ?: return true
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return true
        return try {
            cm.allNetworks.any { net ->
                val caps = cm.getNetworkCapabilities(net) ?: return@any false
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                    caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            }
        } catch (_: Exception) {
            true
        }
    }

    private fun emptyStatsMap(): Map<String, Any> = mapOf(
        "state" to "disconnected",
        "rxBytes" to 0L,
        "txBytes" to 0L,
        "latestHandshakeMs" to 0L,
        "hasPhysicalInternet" to hasUnderlyingInternet()
    )

    private fun mapTunnelState(state: Tunnel.State): String = when (state) {
        Tunnel.State.UP -> "connected"
        Tunnel.State.DOWN -> "disconnected"
        Tunnel.State.TOGGLE -> "connecting"
    }

    private fun emitEvent(data: Map<String, Any>) {
        mainHandler.post {
            try {
                eventSink?.success(data)
            } catch (_: Exception) {
            }
        }
    }
}
