<?php

use App\Console\Commands\SendMorningBrief;
use App\Console\Commands\SendWeatherAlerts;
use App\Models\AlertPush;
use App\Models\UserCity;
use App\Services\CareService;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

// 把到点（包括夜间延迟到 07:00）的关心提醒推出去
Artisan::command('care:deliver', function (CareService $care) {
    $this->info('delivered '.$care->deliverDue());
})->purpose('推送到点的关心提醒');

// 提醒记录只留 30 天
Artisan::command('care:prune', function (CareService $care) {
    $this->info('pruned '.$care->prune());
})->purpose('删除 30 天前的提醒记录');

// 预警推送的记录只用来去重，留 30 天
Artisan::command('alerts:prune', function () {
    $this->info('pruned '.AlertPush::where('created_at', '<', now()->subDays(30))->delete());
})->purpose('删除 30 天前的预警推送记录');

// 临时城市到点自动移除（App 那边也会自己清，这里兜底）
Artisan::command('cities:prune', function () {
    $this->info('pruned '.UserCity::whereNotNull('expires_at')->where('expires_at', '<=', now())->delete());
})->purpose('删除到期的临时城市');

// 推送都走共用包 series-push（config/push.php），没配好时只写日志
Schedule::command('care:deliver')->everyMinute()->withoutOverlapping();
Schedule::command(SendMorningBrief::class)->everyMinute()->withoutOverlapping();
// 预警推送：每 5 分钟查一次常驻城市的预警（预警缓存也是 5 分钟），新出现的黄色及以上预警推给开着预警推送的人
Schedule::command(SendWeatherAlerts::class)->everyFiveMinutes()->withoutOverlapping();
Schedule::command('care:prune')->dailyAt('04:10');
Schedule::command('alerts:prune')->dailyAt('04:20');
Schedule::command('cities:prune')->hourly();
