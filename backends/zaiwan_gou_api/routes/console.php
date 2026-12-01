<?php

use App\Models\Admin;
use App\Models\AnalyticsEvent;
use App\Models\Nudge;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// 汪一下的记录只留 30 天
Artisan::command('nudges:prune', function () {
    $n = Nudge::where('created_at', '<', now()->subDays(30))->delete();
    $this->info("删掉了 {$n} 条 30 天前的汪一下");
})->purpose('删掉 30 天前的“汪一下”记录');

Schedule::command('nudges:prune')->daily();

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
