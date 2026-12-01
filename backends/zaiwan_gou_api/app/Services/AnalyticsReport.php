<?php

namespace App\Services;

use App\Models\AnalyticsEvent;
use App\Models\DailyRecord;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/**
 * 管理后台看的数字（都按手机上的本地日期）：
 * - 活跃：那天打开过 App 的手机数；新装：那天第一次打开的手机数
 * - 次日 / 七日留存：某天第一次打开的手机里，第 2 天 / 第 8 天又打开的比例（需求文档里的次日、七日留存）
 * - 结算卡分享率：那天晒过结算卡的手机 ÷ 那天活跃的手机
 * - 做人天数占比：登录用户上报的每日记录里，狗度低于 30% 的比例（iPhone 不上报，只有安卓）
 */
class AnalyticsReport
{
    public function dau(string $date): int
    {
        return AnalyticsEvent::where('event', 'open')->where('date', $date)->distinct()->count('install');
    }

    public function newInstalls(string $date): int
    {
        return DB::query()->fromSub($this->firstOpens(), 'f')->where('first', $date)->count();
    }

    /** 那天第一次打开的手机里，过了 [$days] 天又打开的比例；人还没满或日子还没到时是 null */
    public function retention(string $cohort, int $days, ?string $today = null): ?float
    {
        $back = CarbonImmutable::parse($cohort)->addDays($days)->toDateString();
        if ($back > ($today ?? now()->toDateString())) {
            return null;
        }
        $installs = DB::query()->fromSub($this->firstOpens(), 'f')->where('first', $cohort)->pluck('install');
        if ($installs->isEmpty()) {
            return null;
        }
        $returned = AnalyticsEvent::where('event', 'open')->where('date', $back)->whereIn('install', $installs)->distinct()->count('install');

        return $returned / $installs->count();
    }

    public function shareRate(string $date): ?float
    {
        $active = $this->dau($date);
        if ($active === 0) {
            return null;
        }

        return AnalyticsEvent::where('event', 'card_shared')->where('date', $date)->distinct()->count('install') / $active;
    }

    public function humanRatio(string $date): ?float
    {
        $records = DailyRecord::where('date', $date);
        $total = (clone $records)->count();
        if ($total === 0) {
            return null;
        }

        return (clone $records)->where('dog_percent', '<', config('dog.human_below'))->count() / $total;
    }

    public function registeredUsers(): int
    {
        return User::count();
    }

    /** 最近 [$days] 天（到 [$until]）每天的活跃、新装、分享率、做人占比，旧的在前 */
    public function series(int $days, ?string $until = null): array
    {
        $end = CarbonImmutable::parse($until ?? now()->toDateString());
        $rows = [];
        for ($i = $days - 1; $i >= 0; $i--) {
            $d = $end->subDays($i)->toDateString();
            $rows[] = [
                'date' => $d,
                'dau' => $this->dau($d),
                'new' => $this->newInstalls($d),
                'share_rate' => $this->shareRate($d),
                'human_ratio' => $this->humanRatio($d),
            ];
        }

        return $rows;
    }

    /** 每台手机第一次打开的日子 */
    private function firstOpens()
    {
        return AnalyticsEvent::query()->where('event', 'open')->groupBy('install')->select('install', DB::raw('MIN(date) as first'));
    }
}
