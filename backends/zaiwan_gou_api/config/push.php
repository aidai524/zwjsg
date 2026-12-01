<?php

/**
 * 推送（汪一下）。共用包 zwjsg/series-push：
 * - iOS：driver = log（开发，只写日志）或 apns（直连苹果推送）
 * - 安卓：driver = log 或 emas（阿里云移动推送）
 * 密钥只放服务器的 .env，不进仓库。
 */
return [
    'ios' => [
        'driver' => env('PUSH_IOS_DRIVER', 'log'),
    ],
    'android' => [
        'driver' => env('PUSH_ANDROID_DRIVER', 'log'),
    ],

    // 苹果开发者后台建的推送密钥（.p8），文件放在服务器上
    'apns' => [
        'key_id' => env('APNS_KEY_ID'),
        'team_id' => env('APNS_TEAM_ID'),
        'bundle_id' => env('APNS_BUNDLE_ID', 'com.zwjsg.zwjsgApp'),
        'key_path' => env('APNS_KEY_PATH'),
        // 用 Xcode 直接装到手机上的（开发证书）走沙盒；App Store、TestFlight 的走正式
        'sandbox' => (bool) env('APNS_SANDBOX', false),
    ],

    // 阿里云移动推送：控制台建的 App 的 AppKey，AccessKey 用只给移动推送权限的子账号
    'emas' => [
        'access_key_id' => env('ALIYUN_PUSH_ACCESS_KEY_ID'),
        'access_key_secret' => env('ALIYUN_PUSH_ACCESS_KEY_SECRET'),
        'app_key' => env('ALIYUN_PUSH_APP_KEY'),
        'endpoint' => env('ALIYUN_PUSH_ENDPOINT', 'cloudpush.aliyuncs.com'),
    ],
];
