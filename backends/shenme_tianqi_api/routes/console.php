<?php

use App\Console\Commands\BuildGhostBoard;
use App\Console\Commands\SendMorningBrief;
use App\Console\Commands\SendRainSoon;
use App\Console\Commands\SendWeatherAlerts;
use App\Models\Admin;
use App\Models\AlertPush;
use App\Models\AnalyticsEvent;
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

// 变天临时提醒（2026-12-01）：常驻城市一小时内要下雨时推一次（也走 series-push）
Schedule::command(SendRainSoon::class)->everyTenMinutes()->withoutOverlapping();

// 全国鬼天气榜（2026-12-01）：每天早上算一次
Schedule::command(BuildGhostBoard::class)->dailyAt('07:20')->timezone('Asia/Shanghai')->withoutOverlapping();

// 匿名使用统计只留 400 天（够看一年的同比）
Artisan::command('analytics:prune', function () {
    $n = AnalyticsEvent::where('date', '<', now()->subDays(400)->toDateString())->delete();
    $this->info("删掉了 {$n} 条 400 天前的使用统计");
})->purpose('删掉 400 天前的匿名使用统计');

Schedule::command('analytics:prune')->daily();

// 管理后台（/admin）的账号：和 App 用户分开，邮箱 + 密码；已经有了就改密码
Artisan::command('admin:create {email} {--name=管理员}', function (string $email) {
    $password = (string) $this->secret('密码（至少 10 位，不显示）');
    if (mb_strlen($password) < 10) {
        $this->error('密码太短了，至少 10 位');

        return 1;
    }
    if ($this->secret('再输一遍') !== $password) {
        $this->error('两次不一样');

        return 1;
    }
    $admin = Admin::updateOrCreate(['email' => $email], ['name' => $this->option('name'), 'password' => $password]);
    $this->info(($admin->wasRecentlyCreated ? '建好了' : '改好了密码')."：{$email}，到 /admin 登录");

    return 0;
})->purpose('建一个管理后台账号（已经有了就改密码）');
