package com.zwjsg.shenme_tianqi

import android.Manifest
import android.app.Activity
import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.alibaba.sdk.android.push.CommonCallback
import com.alibaba.sdk.android.push.noonesdk.PushInitConfig
import com.alibaba.sdk.android.push.noonesdk.PushServiceFactory
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 推送（2026-12-01）：阿里云移动推送，和“再玩我是狗”的 PushPlugin 同一套做法。
 * 拿到设备号（deviceId）交给 Flutter，Flutter 再交给后端；早安播报、预警、关心群提醒都推到这里。
 * - AppKey、AppSecret 在 android/local.properties 里（emas.appKey、emas.appSecret，不进仓库），没配就什么都不做
 * - 同意隐私政策以后才初始化 SDK（Flutter 存的 flutter.privacy_version 有值）；打开 App 时只在登录后登记过推送的手机上初始化
 *   （Flutter 存的 flutter.push_token 有值，退出登录会清掉），没登录的人不启动推送 SDK
 * - 通知由 PushReceiver 画出来、点开也由它交回来：点开的那条交给 Flutter（[deliverTap]），Flutter 打开对应的页面
 * - 只走阿里云自己的通道：App 被杀掉后收不到；小米、华为、OPPO、vivo、荣耀的厂商通道要各家开发者账号，上架前再接
 */
class PushPlugin(private val activity: Activity, messenger: BinaryMessenger) {

    companion object {
        /** 通知渠道：和后端 App\Support\PushChannels 一样（Flutter 测试会对一遍），后端推送时带的 AndroidNotificationChannel 就是它 */
        const val CHANNEL_MORNING = "morning"
        const val CHANNEL_ALERT = "alert"
        const val CHANNEL_CARE = "care"
        const val CHANNEL_RAIN = "rain"
        private const val REQ_NOTIFY = 41

        /** 问过安卓 13 的通知权限没有（问过还没开的，只能去系统设置开） */
        private const val PREF_ASKED = "push_permission_asked"

        @Volatile
        private var initialized = false

        /** 点开的推送，Flutter 还没准备好时先放着（冷启动时点的那条） */
        @Volatile
        private var pendingTap: Map<String, String>? = null

        /** Flutter 那边已经在接点开的推送了的那个（Activity 重建时会换） */
        @Volatile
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
                    createChannels(app)
                    // 状态栏上的小图标用单色的那张（翻白眼的云），不然是一块白方块
                    PushServiceFactory.getCloudPushService().setNotificationSmallIcon(R.drawable.ic_launcher_monochrome)
                    initialized = true
                }
            }
        }

        /** 四个通知渠道，用户可以在系统设置里分别关。推送到了没建的渠道上安卓不显示，所以初始化时就建好 */
        fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            fun channel(id: String, name: String, importance: Int, about: String) {
                if (manager.getNotificationChannel(id) != null) return
                manager.createNotificationChannel(NotificationChannel(id, name, importance).apply { description = about })
            }
            channel(CHANNEL_MORNING, "早安播报", NotificationManager.IMPORTANCE_DEFAULT, "每天早上一句话天气，按常驻城市")
            channel(CHANNEL_ALERT, "天气预警", NotificationManager.IMPORTANCE_HIGH, "常驻城市新发布黄色及以上预警时推一次，原文照登")
            channel(CHANNEL_CARE, "关心提醒", NotificationManager.IMPORTANCE_HIGH, "关心群里家人的提醒，和你的提醒被点了“收到 ♥”")
            channel(CHANNEL_RAIN, "下雨提醒", NotificationManager.IMPORTANCE_DEFAULT, "常驻城市一小时内要下雨、下雪时提醒一次")
        }

        /** 用户点开了一条推送（PushReceiver 交过来）：Flutter 在接就马上交，没在接就先放着 */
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
                "permission" -> result.success(permission())
                "openSettings" -> {
                    openSettings()
                    result.success(null)
                }
                // Flutter 开始接点开的推送了：冷启动时点的那条交过去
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
        // 安卓 13 起发通知要先问；用到时（建群、进群，设置里打开推送）才问
        if (ask && Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            activity.getSharedPreferences("push", Context.MODE_PRIVATE).edit().putBoolean(PREF_ASKED, true).apply()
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

    /** granted：开了；not_determined：安卓 13 起还没问过；denied：关了或者问过没给 */
    private fun permission(): String {
        val manager = activity.getSystemService(NotificationManager::class.java)
        if (manager?.areNotificationsEnabled() == true) return "granted"
        val asked = activity.getSharedPreferences("push", Context.MODE_PRIVATE).getBoolean(PREF_ASKED, false)
        return if (Build.VERSION.SDK_INT >= 33 && !asked) "not_determined" else "denied"
    }

    /** 系统设置里这个 App 的通知页 */
    private fun openSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}"))
        }
        runCatching { activity.startActivity(intent) }
    }
}
