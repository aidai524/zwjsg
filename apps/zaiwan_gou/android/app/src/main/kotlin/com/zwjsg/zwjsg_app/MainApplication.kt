package com.zwjsg.zwjsg_app

import android.app.Application

class MainApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // 阿里云移动推送：同意了隐私政策、配了 AppKey 才初始化（合规要求；推送的通道进程也走这里）
        PushPlugin.initIfAllowed(this)
    }
}
