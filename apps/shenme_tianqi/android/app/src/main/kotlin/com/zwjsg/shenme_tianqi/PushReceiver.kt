package com.zwjsg.shenme_tianqi

import android.content.Context
import com.alibaba.sdk.android.push.MessageReceiver
import com.alibaba.sdk.android.push.notification.CPushMessage

/**
 * 阿里云移动推送 SDK 4.x 收到推送后发广播给 App 里注册的接收器，由它把通知画出来（没注册的话通知不显示）；
 * 用户点开通知时也发广播到这里，带着后端推送里的数据（AndroidExtParameters，比如 type、location_id）。
 * 点开的交给 PushPlugin，再交给 Flutter 打开对应的页面。SDK 接着会把 App 打开（推送里写的是打开 App）。
 */
class PushReceiver : MessageReceiver() {
    override fun onNotificationOpened(context: Context?, title: String?, summary: String?, extraMap: MutableMap<String, String>?) {
        PushPlugin.deliverTap(extraMap?.toMap() ?: emptyMap())
    }

    override fun onNotification(context: Context?, title: String?, summary: String?, extraMap: MutableMap<String, String>?) {
        // 通知 SDK 自己画好了，这里不用管
    }

    override fun onMessage(context: Context?, message: CPushMessage?) {
        // 只发通知，不发透传消息
    }

    override fun onNotificationRemoved(context: Context?, messageId: String?) {
        // 划掉了就算了
    }
}
