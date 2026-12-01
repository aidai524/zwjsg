package com.zwjsg.shenme_tianqi

import android.app.Application

class MainApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // 阿里云移动推送：同意了隐私政策、登录后登记过推送、配了 AppKey 才初始化（合规要求）
        PushPlugin.initIfAllowed(this)
    }
}
