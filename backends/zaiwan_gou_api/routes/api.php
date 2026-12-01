<?php

use App\Http\Controllers\Api\AnalyticsController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\AvatarController;
use App\Http\Controllers\Api\AvatarExportController;
use App\Http\Controllers\Api\BreedController;
use App\Http\Controllers\Api\DailyRecordController;
use App\Http\Controllers\Api\GroupController;
use App\Http\Controllers\Api\MeController;
use App\Http\Controllers\Api\NudgeController;
use App\Http\Controllers\Api\PushDeviceController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function () {
    Route::post('auth/sms/send', [AuthController::class, 'sendSms'])->middleware('throttle:sms');
    Route::post('auth/sms/login', [AuthController::class, 'smsLogin'])->middleware('throttle:10,1');
    Route::post('auth/wechat/login', [AuthController::class, 'wechatLogin']);
    // 系列里其他 App 的后端凭导出码取一次形象：不用登录，要带系列密钥
    Route::post('avatar-exports/redeem', [AvatarExportController::class, 'redeem'])->middleware('throttle:30,1');
    // 匿名使用统计：不用登录，按随机生成的安装号记；关掉统计时把这台手机交过的删掉
    Route::post('analytics/events', [AnalyticsController::class, 'store'])->middleware('throttle:30,1');
    Route::delete('analytics/install', [AnalyticsController::class, 'destroy'])->middleware('throttle:10,1');

    Route::middleware(['auth:sanctum', 'throttle:api'])->group(function () {
        Route::post('auth/logout', [AuthController::class, 'logout']);

        Route::get('me', [MeController::class, 'show']);
        Route::patch('me/settings', [MeController::class, 'updateSettings']);
        Route::delete('me', [MeController::class, 'destroy']);
        Route::post('me/avatar', [AvatarController::class, 'store']);
        Route::post('me/avatar/export', [AvatarExportController::class, 'store'])->middleware('throttle:10,1');
        // 能收推送的设备（汪一下）
        Route::put('me/push-device', [PushDeviceController::class, 'update']);
        Route::delete('me/push-device', [PushDeviceController::class, 'destroy']);

        Route::get('daily-records', [DailyRecordController::class, 'index']);
        Route::put('daily-records/{date}', [DailyRecordController::class, 'upsert']);

        Route::get('breeds', [BreedController::class, 'index']);

        // 群组（原“狗群”）
        Route::get('groups', [GroupController::class, 'index']);
        Route::post('groups', [GroupController::class, 'store'])->middleware('throttle:10,1');
        Route::post('groups/join', [GroupController::class, 'join'])->middleware('throttle:20,1');
        Route::get('groups/{dogGroup}', [GroupController::class, 'show']);
        Route::patch('groups/{dogGroup}', [GroupController::class, 'update']);
        Route::patch('groups/{dogGroup}/me', [GroupController::class, 'updateMe']);
        Route::post('groups/{dogGroup}/leave', [GroupController::class, 'leave']);
        Route::post('groups/{dogGroup}/nudges', [NudgeController::class, 'store'])->middleware('throttle:30,1');
        Route::get('nudges/inbox', [NudgeController::class, 'inbox']);
        Route::post('nudges/seen', [NudgeController::class, 'seen']);
    });
});
