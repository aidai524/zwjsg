package com.zwjsg.shenme_tianqi.location

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

/**
 * 定位（2026-12-01）：只要粗略位置（ACCESS_COARSE_LOCATION，不申请精确定位），点“用我的位置”时才要权限，取到一次就停。
 * 不用 Google 的定位服务（国内手机多半没有），用系统 LocationManager 的网络定位；先看两小时内的缓存位置。
 * 坐标在这里就四舍五入到 0.1°（约 10 公里，区县级）再交给 Flutter，App 只拿它去问服务端是哪个区县，不存。
 * 通道 shenmetianqi/location 的 coarse：成功给 {lat, lon}，失败的错误码是 denied / disabled / timeout / failed / busy
 */
class LocationChannel(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    companion object {
        const val REQUEST_CODE = 7301
        private const val TIMEOUT_MS = 15_000L
        private const val CACHE_MS = 2 * 60 * 60 * 1000L
    }

    private var pending: MethodChannel.Result? = null
    private val handler = Handler(Looper.getMainLooper())
    private var cancel: (() -> Unit)? = null

    init {
        MethodChannel(messenger, "shenmetianqi/location").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "coarse") {
            result.notImplemented()
            return
        }
        if (pending != null) {
            result.error("busy", null, null)
            return
        }
        pending = result
        if (granted()) {
            fetch()
        } else if (Build.VERSION.SDK_INT >= 23) {
            activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION), REQUEST_CODE)
        } else {
            finish(error = "denied")
        }
    }

    /** MainActivity 收到权限结果后转过来；是自己的请求就返回 true */
    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        if (pending == null) return true
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) fetch() else finish(error = "denied")
        return true
    }

    private fun granted(): Boolean =
        Build.VERSION.SDK_INT < 23 ||
            activity.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun fetch() {
        val lm = activity.getSystemService(LocationManager::class.java)
        if (lm == null) {
            finish(error = "failed")
            return
        }
        val providers = buildList {
            add(LocationManager.NETWORK_PROVIDER)
            if (Build.VERSION.SDK_INT >= 31) add(LocationManager.FUSED_PROVIDER)
            add(LocationManager.PASSIVE_PROVIDER)
        }.filter { lm.allProviders.contains(it) }

        // 两小时内的缓存位置就够用（只要区县级）
        val cached = providers.mapNotNull {
            try {
                lm.getLastKnownLocation(it)
            } catch (_: SecurityException) {
                null
            }
        }.maxByOrNull { it.time }
        if (cached != null && System.currentTimeMillis() - cached.time < CACHE_MS) {
            reply(cached)
            return
        }

        val provider = providers.firstOrNull { it != LocationManager.PASSIVE_PROVIDER && lm.isProviderEnabled(it) }
        if (provider == null) {
            finish(error = "disabled")
            return
        }
        handler.postDelayed({ finish(error = "timeout") }, TIMEOUT_MS)
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                val signal = CancellationSignal()
                cancel = { signal.cancel() }
                lm.getCurrentLocation(provider, signal, activity.mainExecutor) { loc ->
                    if (loc != null) reply(loc) else finish(error = "failed")
                }
            } else {
                val listener = object : LocationListener {
                    override fun onLocationChanged(location: Location) = reply(location)

                    @Deprecated("系统接口要求实现")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

                    override fun onProviderEnabled(provider: String) {}

                    override fun onProviderDisabled(provider: String) {}
                }
                cancel = { lm.removeUpdates(listener) }
                @Suppress("DEPRECATION")
                lm.requestSingleUpdate(provider, listener, Looper.getMainLooper())
            }
        } catch (_: SecurityException) {
            finish(error = "denied")
        } catch (_: IllegalArgumentException) {
            finish(error = "failed")
        }
    }

    private fun reply(loc: Location) {
        finish(value = mapOf("lat" to round1(loc.latitude), "lon" to round1(loc.longitude)))
    }

    private fun round1(v: Double): Double = (v * 10).roundToInt() / 10.0

    private fun finish(value: Any? = null, error: String? = null) {
        handler.removeCallbacksAndMessages(null)
        cancel?.invoke()
        cancel = null
        val r = pending ?: return
        pending = null
        if (error != null) r.error(error, null, null) else r.success(value)
    }
}
