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
 * - 只走阿里云自己的通道：App 被杀掉后收不到；小米、华为、OPPO、vivo、荣耀的厂商通道要各家开发者账号，上架前再接
 */
class PushPlugin(private val activity: Activity, messenger: BinaryMessenger) {

    companion object {
        /** 汪一下的通知渠道（后端推送时带的 AndroidNotificationChannel 一样） */
        const val CHANNEL_ID = "nudge"
        private const val REQ_NOTIFY = 31

        @Volatile
        private var initialized = false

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
            }
        }
    }

    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, "zwjsg/push").setMethodCallHandler { call, result ->
            when (call.method) {
                "register" -> register(call.argument<Boolean>("ask") == true, result)
                else -> result.notImplemented()
            }
        }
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
        createChannel()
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

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = activity.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "汪一下", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "群里的狗友叫你放下手机"
            }
        )
    }
}
