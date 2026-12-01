<?php

namespace App\Providers;

use App\Services\PushService;
use Series\Auth\Sms\SmsSender;
use Series\Auth\Sms\SmsSenders;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;
use Series\Push\Pushers;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        // 按 SMS_DRIVER 选：log（开发，验证码写日志）/ aliyun（阿里云短信）
        $this->app->bind(SmsSender::class, fn ($app) => SmsSenders::fromConfig(
            (array) config('services.sms'),
            $app->environment('production'),
        ));
        // 推送：按 config/push.php 给 iOS、安卓各选驱动（log / apns / emas），共用包 series-push
        $this->app->singleton(PushService::class, fn () => new PushService(
            fn (string $platform) => Pushers::fromConfig((array) config('push'), $platform),
        ));
    }

    public function boot(): void
    {
        // 同一手机号 1 分钟 1 次、同一 IP 1 小时 20 次
        RateLimiter::for('sms', function (Request $request) {
            return [
                Limit::perMinute(1)->by('sms-phone:'.$request->input('phone')),
                Limit::perHour(20)->by('sms-ip:'.$request->ip()),
            ];
        });

        // 天气和城市搜索不用登录，按 IP 限流，保护和风天气的调用量
        RateLimiter::for('weather', function (Request $request) {
            return Limit::perMinute(60)->by($request->user()?->id ?: $request->ip());
        });

        RateLimiter::for('api', function (Request $request) {
            return Limit::perMinute(120)->by($request->user()?->id ?: $request->ip());
        });
    }
}
