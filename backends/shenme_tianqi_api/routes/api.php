<?php

use App\Http\Controllers\Api\AnalyticsController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\AvatarController;
use App\Http\Controllers\Api\BoardController;
use App\Http\Controllers\Api\CareGroupController;
use App\Http\Controllers\Api\CityController;
use App\Http\Controllers\Api\DexController;
use App\Http\Controllers\Api\MeController;
use App\Http\Controllers\Api\MuteController;
use App\Http\Controllers\Api\PushDeviceController;
use App\Http\Controllers\Api\QuipController;
use App\Http\Controllers\Api\ReminderController;
use App\Http\Controllers\Api\WeatherController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function () {
    Route::post('auth/sms/send', [AuthController::class, 'sendSms'])->middleware('throttle:sms');
    Route::post('auth/sms/login', [AuthController::class, 'smsLogin'])->middleware('throttle:10,1');
    Route::post('auth/wechat/login', [AuthController::class, 'wechatLogin']);
    // 从“再玩我是狗”导入形象：不登录也能用，App 先存在手机上，登录后再传上来
    Route::post('avatar/import', [AvatarController::class, 'import'])->middleware('throttle:10,1');

    // 匿名使用统计（2026-12-01）：不登录，只交事件次数和随机安装号；设置里关掉时删掉这台手机交过的
    Route::post('analytics/events', [AnalyticsController::class, 'store'])->middleware('throttle:30,1');
    Route::delete('analytics/install', [AnalyticsController::class, 'destroy'])->middleware('throttle:10,1');

    // 投稿页要的：能投哪些天气、字数上限
    Route::get('quips/meta', [QuipController::class, 'meta']);

    // 不登录也能看天气（先看再注册）。登录了的人查天气算打开过 App（早安播报的“不打扰”看它）
    Route::middleware('throttle:weather')->group(function () {
        Route::get('cities/search', [CityController::class, 'search']);
        // 定位：坐标先在手机上四舍五入到 0.1°，只查是哪个区县，不存
        Route::get('cities/locate', [CityController::class, 'locate']);
        Route::get('weather/{locationId}', [WeatherController::class, 'show'])->middleware('app.open');
        Route::get('weather/{locationId}/minutely', [WeatherController::class, 'minutely']);
        Route::get('board', [BoardController::class, 'show']);
        // 桌面小组件自己定时来取，不登录
        Route::get('widget/{locationId}', [WeatherController::class, 'widget']);
    });

    Route::middleware(['auth:sanctum', 'throttle:api', 'app.open'])->group(function () {
        Route::post('auth/logout', [AuthController::class, 'logout']);

        Route::get('me', [MeController::class, 'show']);
        Route::patch('me/settings', [MeController::class, 'updateSettings']);
        Route::delete('me', [MeController::class, 'destroy']);
        Route::post('me/avatar', [AvatarController::class, 'store']);
        Route::delete('me/avatar', [AvatarController::class, 'destroy']);
        // 推送：登记、删掉这台手机的推送设备号
        Route::put('me/push-device', [PushDeviceController::class, 'update']);
        Route::delete('me/push-device', [PushDeviceController::class, 'destroy']);

        Route::get('cities', [CityController::class, 'index']);
        Route::post('cities', [CityController::class, 'store']);
        Route::patch('cities/{city}', [CityController::class, 'update']);
        Route::delete('cities/{city}', [CityController::class, 'destroy']);

        Route::get('care-groups', [CareGroupController::class, 'index']);
        Route::post('care-groups', [CareGroupController::class, 'store']);
        Route::post('care-groups/join', [CareGroupController::class, 'join'])->middleware('throttle:20,1');
        Route::get('care-groups/{careGroup}', [CareGroupController::class, 'show']);
        Route::patch('care-groups/{careGroup}', [CareGroupController::class, 'update']);
        Route::post('care-groups/{careGroup}/leave', [CareGroupController::class, 'leave']);

        Route::post('reminders', [ReminderController::class, 'store']);
        Route::get('reminders/inbox', [ReminderController::class, 'inbox']);
        Route::post('reminders/{reminder}/ack', [ReminderController::class, 'ack']);

        Route::get('me/dex', [DexController::class, 'index']);
        Route::put('me/dex', [DexController::class, 'sync']);

        Route::get('quips/submissions', [QuipController::class, 'index']);
        Route::post('quips/submissions', [QuipController::class, 'store'])->middleware('throttle:20,1');

        Route::get('mutes', [MuteController::class, 'index']);
        Route::post('mutes', [MuteController::class, 'store']);
        Route::delete('mutes/{mute}', [MuteController::class, 'destroy']);
    });
});
