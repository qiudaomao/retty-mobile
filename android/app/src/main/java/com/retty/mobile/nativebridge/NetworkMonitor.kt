package com.retty.mobile.nativebridge

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper

/**
 * Watches the default system network route (Wi-Fi <-> 5G/Cellular, VPN/Tailscale,
 * offline <-> online) via [ConnectivityManager.registerDefaultNetworkCallback] and
 * invokes [onNetworkChanged] (debounced on the main thread) whenever the active route
 * switches or recovers after a drop so Retty immediately recycles stale SSH/WS sockets.
 */
class NetworkMonitor(
    context: Context,
    private val onNetworkChanged: () -> Unit,
) {
    private val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private companion object {
        const val SETTLE_DEBOUNCE_MS = 1_500L
        const val ROAMING_OFFLINE_GRACE_MS = 3_000L
        const val NOTIFY_COOLDOWN_MS = 8_000L
    }

    private data class RouteSignature(
        val handle: Long,
        val transportsMask: Int,
    )

    private var registered = false
    private var baseline: RouteSignature? = null
    private var lastCommitted: RouteSignature? = null
    private var offlineSinceMs: Long? = null
    private var lastNotifiedAtMs: Long = 0L
    private var pendingDispatch: Runnable? = null

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            val caps = cm?.getNetworkCapabilities(network)
            handleRoute(network, caps)
        }

        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
            handleRoute(network, caps)
        }

        override fun onLost(network: Network) {
            mainHandler.post {
                val active = cm?.activeNetwork
                if (active == null || active.networkHandle == network.networkHandle) {
                    if (offlineSinceMs == null) {
                        offlineSinceMs = System.currentTimeMillis()
                    }
                    cancelPending()
                }
            }
        }
    }

    fun start() {
        val mgr = cm ?: return
        if (registered) return
        val active = mgr.activeNetwork
        if (active != null) {
            val sig = buildSignature(active, mgr.getNetworkCapabilities(active))
            baseline = sig
            lastCommitted = sig
        }
        runCatching {
            mgr.registerDefaultNetworkCallback(callback)
            registered = true
        }
    }

    fun stop() {
        cancelPending()
        val mgr = cm ?: return
        if (!registered) return
        runCatching { mgr.unregisterNetworkCallback(callback) }
        registered = false
    }

    private fun buildSignature(network: Network, caps: NetworkCapabilities?): RouteSignature {
        var mask = 0
        if (caps != null) {
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) mask = mask or 1
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) mask = mask or 2
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) mask = mask or 4
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) mask = mask or 8
        }
        return RouteSignature(handle = network.networkHandle, transportsMask = mask)
    }

    private fun handleRoute(network: Network, caps: NetworkCapabilities?) {
        if (caps != null && !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
            return
        }
        val sig = buildSignature(network, caps)
        mainHandler.post {
            val now = System.currentTimeMillis()
            if (baseline == null && offlineSinceMs == null) {
                baseline = sig
                lastCommitted = sig
                return@post
            }
            val offlineDuration = offlineSinceMs?.let { now - it } ?: 0L
            val hadRealDrop = offlineDuration >= ROAMING_OFFLINE_GRACE_MS
            val routeChanged = lastCommitted != sig

            // Ignore brief (< 3s) Wi-Fi AP roaming blips that recover on the same network route.
            if (!routeChanged && !hadRealDrop) {
                offlineSinceMs = null
                cancelPending()
                return@post
            }

            cancelPending()
            val cooldownRemaining = (NOTIFY_COOLDOWN_MS - (now - lastNotifiedAtMs)).coerceAtLeast(0L)
            val delayMs = maxOf(SETTLE_DEBOUNCE_MS, cooldownRemaining)
            val pendingDrop = hadRealDrop
            val task = Runnable {
                pendingDispatch = null
                val stillDifferent = pendingDrop || lastCommitted != sig
                lastCommitted = sig
                offlineSinceMs = null
                if (stillDifferent) {
                    lastNotifiedAtMs = System.currentTimeMillis()
                    onNetworkChanged()
                }
            }
            pendingDispatch = task
            mainHandler.postDelayed(task, delayMs)
        }
    }

    private fun cancelPending() {
        pendingDispatch?.let { mainHandler.removeCallbacks(it) }
        pendingDispatch = null
    }
}
