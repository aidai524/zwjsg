package com.zwjsg.shenme_tianqi

import com.zwjsg.shenme_tianqi.location.LocationChannel
import com.zwjsg.shenme_tianqi.widget.HomeWidgetChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var location: LocationChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 本 App 自己的原生通道：桌面小组件、定位（只要粗略位置）
        HomeWidgetChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        location = LocationChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (location?.onPermissionResult(requestCode, grantResults) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
}
