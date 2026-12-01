package com.zwjsg.zwjsg_app

import android.Manifest
import android.app.Activity
import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.alibaba.sdk.android.push.CommonCallback
import com.alibaba.sdk.android.push.noonesdk.PushInitConfig
import com.alibaba.sdk.android.push.noonesdk.PushServiceFactory
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 推送（汪一下，2026-11-27）：阿里云移动推送。拿到设备号（deviceId）交给 Flutter，Flutter 再交给后端。
 * - AppKey、AppSecret 在 android/local.properties 里（emas.appKey、emas.appSecret，不进仓库），没配就什么都不做
 * - 同意隐私政策以后才初始化 SDK（Flutter 存的 flutter.privacy_version 有值）；打开 App 时只在登录后登记过推送的手机上初始化
 *   （Flutter 存的 flutter.push_token 有值，退出登录会清掉），没登录的人不启动推送 SDK
 * - 通知由 PushReceiver 画出来（SDK 4.x 不注册接收器就不显示）；点开的那条也由它交回来，再交给 Flutter（[deliverTap]）打开那个群
 * - 只走阿里云自己的通道：App 被杀掉后收不到；小米、华为、OPPO、vivo、荣耀的厂商通道要各家开发者账号，上架前再接
 */
class PushPlugin(private val activity: Activity, messenger: BinaryMessenger) {

    companion object {
        /** 汪一下的通知渠道（后端推送时带的 AndroidNotificationChannel 一样） */
        const val CHANNEL_ID = "nudge"
        private const val REQ_NOTIFY = 31

        @Volatile
        private var initialized = false

        /** 点开的推送，Flutter 还没准备好时先放着（点通知冷启动时的那条） */
        private var pendingTap: Map<String, String>? = null

        /** Flutter 那边已经在接点开的推送了的那个（Activity 重建时会换）；只在主线程读写 */
        private var live: PushPlugin? = null

        private val main = Handler(Looper.getMainLooper())

        fun configured(): Boolean = BuildConfig.EMAS_APP_KEY.isNotEmpty() && BuildConfig.EMAS_APP_SECRET.isNotEmpty()

        private fun flutterPrefs(context: Context) =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        /** Flutter 的 shared_preferences 存的“同意了第几版隐私政策” */
        private fun consented(context: Context): Boolean = flutterPrefs(context).getLong("flutter.privacy_version", 0L) > 0L

        /** 登录后登记过推送（AppState 存的 push_token） */
        private fun registeredBefore(context: Context): Boolean = flutterPrefs(context).contains("flutter.push_token")

        /** [onLaunch]：打开 App 时（Application.onCreate），只在登记过推送的手机上初始化 */
        fun initIfAllowed(app: Application, onLaunch: Boolean = true) {
            if (initialized || !configured() || !consented(app)) return
            if (onLaunch && !registeredBefore(app)) return
            synchronized(this) {
                if (initialized) return
                runCatching {
                    PushServiceFactory.init(
                        PushInitConfig.Builder()
                            .application(app)
                            .appKey(BuildConfig.EMAS_APP_KEY)
                            .appSecret(BuildConfig.EMAS_APP_SECRET)
                            .build()
                    )
                    initialized = true
                }
                if (!initialized) return
                // 推送到了没建的渠道上安卓不显示，所以一初始化就建好（不等 register）
                runCatching { createChannel(app) }
                // 状态栏上的小图标：单色的狗头剪影（ic_launcher_monochrome 裁掉自适应图标四周的留白、缩到 24dp），
                // 不设的话用 App 图标，在状态栏上是一块白
                runCatching { PushServiceFactory.getCloudPushService().setNotificationSmallIcon(R.drawable.ic_notification) }
            }
        }

        private fun createChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "汪一下", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "群里的狗友叫你放下手机"
                }
            )
        }

        /** 用户点开了一条推送（PushReceiver 交过来）：Flutter 在接就马上交，没在接就先放着，等它来要（ready） */
        fun deliverTap(data: Map<String, String>) {
            main.post {
                val plugin = live
                if (plugin != null) plugin.channel.invokeMethod("tap", data) else pendingTap = data
            }
        }
    }

    private val channel = MethodChannel(messenger, "zwjsg/push")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "register" -> register(call.argument<Boolean>("ask") == true, result)
                // Flutter 开始接点开的推送了：点通知冷启动时的那条交过去
                "ready" -> {
                    live = this
                    result.success(pendingTap)
                    pendingTap = null
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Activity 关了：别再往这个引擎交点开的推送 */
    fun detach() {
        if (live === this) live = null
        channel.setMethodCallHandler(null)
    }

    private fun register(ask: Boolean, result: MethodChannel.Result) {
        if (!configured()) {
            result.success(null)
            return
        }
        initIfAllowed(activity.application, onLaunch = false)
        if (!initialized) {
            result.success(null)
            return
        }
        // 安卓 13 起发通知要先问；建群、进群时才问
        if (ask && Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
        }
        val answered = AtomicBoolean(false)
        fun answer(deviceId: String?) {
            if (answered.compareAndSet(false, true)) main.post { result.success(deviceId) }
        }
        val service = PushServiceFactory.getCloudPushService()
        runCatching {
            service.register(activity.applicationContext, object : CommonCallback {
                override fun onSuccess(response: String?) = answer(service.deviceId)
                override fun onFailed(errorCode: String?, errorMessage: String?) = answer(null)
            })
        }.onFailure { answer(null) }
        // 一直不回就算了，下次打开再试
        main.postDelayed({ answer(null) }, 10_000)
    }
}
