package com.weenas.castbay.ui.screen

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.net.Inet4Address

internal data class FoundMac(val title: String, val host: String, val port: Int, val fp: String)

@Suppress("DEPRECATION")
internal class Discovery(context: Context, private val update: (List<FoundMac>) -> Unit) :
    NsdManager.DiscoveryListener {
    private val manager = context.getSystemService(NsdManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val queue = linkedMapOf<String, NsdServiceInfo>()
    private val devices = linkedMapOf<String, FoundMac>()
    private val present = mutableSetOf<String>()
    private var running = false
    private var resolving = false
    private var ticket = 0

    fun start() {
        running = true
        runCatching { manager.discoverServices("_maccast._tcp.", NsdManager.PROTOCOL_DNS_SD, this) }
    }
    fun stop() {
        running = false
        main.removeCallbacksAndMessages(null)
        runCatching { manager.stopServiceDiscovery(this) }
    }
    override fun onServiceFound(info: NsdServiceInfo) {
        main.post {
            if (!running || present.size >= 32) return@post
            present.add(info.serviceName)
            queue[info.serviceName] = info
            next()
        }
    }
    override fun onServiceLost(info: NsdServiceInfo) {
        main.post {
            if (!running) return@post
            present.remove(info.serviceName)
            queue.remove(info.serviceName)
            devices.remove(info.serviceName)
            publish()
        }
    }
    private fun publish() = update(devices.values.distinctBy { it.fp })
    private fun next() {
        if (!running || resolving || queue.isEmpty()) return
        val info = queue.remove(queue.keys.first()) ?: return
        resolving = true
        val id = ++ticket
        fun done(result: NsdServiceInfo?) {
            main.post {
                if (!running || id != ticket || !resolving) return@post
                resolving = false
                if (result != null && info.serviceName in present) {
                    val fp = result.attributes["fp"]?.decodeToString().orEmpty()
                    val hosts = if (Build.VERSION.SDK_INT >= 34) result.hostAddresses else listOfNotNull(result.host)
                    val ip = hosts.firstOrNull { it is Inet4Address && it.isSiteLocalAddress }?.hostAddress
                    if (ip != null && fp.matches(Regex("[0-9a-f]{64}")) && result.port in 1..65535) {
                        devices[info.serviceName] = FoundMac(info.serviceName, ip, result.port, fp)
                        publish()
                    }
                }
                next()
            }
        }
        main.postDelayed({ done(null) }, 5500)
        runCatching {
            manager.resolveService(info, object : NsdManager.ResolveListener {
                override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) = done(null)
                override fun onServiceResolved(serviceInfo: NsdServiceInfo) = done(serviceInfo)
            })
        }.onFailure { done(null) }
    }
    override fun onDiscoveryStarted(type: String) {}
    override fun onDiscoveryStopped(type: String) {}
    override fun onStartDiscoveryFailed(type: String, code: Int) {}
    override fun onStopDiscoveryFailed(type: String, code: Int) {}
}
