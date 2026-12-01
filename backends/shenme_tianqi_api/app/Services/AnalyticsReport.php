<?php

namespace App\Services;

use App\Models\AnalyticsEvent;
use App\Models\CareGroup;
use App\Models\Mute;
use App\Models\Reminder;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/**
 * 管理后台看的数字（需求文档“数据指标”那一节）。
 * App 交的匿名统计（都按手机上的本地日期）：
 * - 活跃：那天打开过 App 的手机数；新装：那天第一次打开的手机数；次日 / 七日留存
 * - 决策卡点开率、晒卡率、看鬼天气榜的比例：那天做过这件事的手机 ÷ 那天活跃的手机
 * - 早安推送打开率（约）：那天点推送进来的手机 ÷ 开着早安播报的账号（收没收到推送服务端不知道，只能估）
 * 服务端自己的数（只有登录的人）：提醒回执率、群静音率、关心群拉新、通知关闭率、毒舌档位分布
 */
class AnalyticsReport
{
    public function dau(string $date): int
    {
        return $this->installsWith('open', $date);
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

    /** 那天做过 [$event] 的手机 ÷ 那天活跃的手机 */
    public function rate(string $event, string $date): ?float
    {
        $active = $this->dau($date);

        return $active === 0 ? null : $this->installsWith($event, $date) / $active;
    }

    /** 早安推送打开率（估）：那天点推送进来的手机 ÷ 开着早安播报的账号 */
    public function pushOpenRate(string $date): ?float
    {
        $subscribed = User::where('morning_push_on', true)->count();

        return $subscribed === 0 ? null : min(1, $this->installsWith('push_opened', $date) / $subscribed);
    }

    public function registeredUsers(): int
    {
        return User::count();
    }

    /** 最近 [$days] 天发出去（没被静音、没被合并）的提醒里，点了“收到 ♥”的比例 */
    public function ackRate(int $days = 7): ?float
    {
        $delivered = Reminder::whereNotNull('delivered_at')->where('suppressed', false)->whereNull('merged_into_id')
            ->where('delivered_at', '>=', now()->subDays($days));
        $total = (clone $delivered)->count();

        return $total === 0 ? null : (clone $delivered)->whereNotNull('acked_at')->count() / $total;
    }

    /** 在关心群里的人，静音了别人或整个群的比例 */
    public function muteRate(): ?float
    {
        $inGroups = DB::table('care_group_members')->distinct()->count('user_id');

        return $inGroups === 0 ? null : Mute::distinct()->count('user_id') / $inGroups;
    }

    /** 关心群拉新（估）：最近 [$days] 天被拉进群、而且进群前一天之内才注册的人（不算建群的人） */
    public function careInvites(int $days = 30): int
    {
        return DB::table('care_group_members')
            ->join('users', 'users.id', '=', 'care_group_members.user_id')
            ->join('care_groups', 'care_groups.id', '=', 'care_group_members.care_group_id')
            ->whereColumn('care_groups.owner_id', '!=', 'care_group_members.user_id')
            ->where('care_group_members.created_at', '>=', now()->subDays($days))
            ->get(['users.created_at as registered', 'care_group_members.created_at as joined'])
            ->filter(fn ($r) => CarbonImmutable::parse($r->joined)->diffInHours(CarbonImmutable::parse($r->registered), true) <= 24)
            ->count();
    }

    /** 关掉早安播报的账号比例 */
    public function pushOffRate(): ?float
    {
        $total = User::count();

        return $total === 0 ? null : User::where('morning_push_on', false)->count() / $total;
    }

    /** 毒舌档位分布（登录的人）：[正经, 损友, 毒舌] 各占多少 */
    public function snarkShares(): ?array
    {
        $total = User::count();
        if ($total === 0) {
            return null;
        }
        $counts = User::query()->groupBy('snark_level')->pluck(DB::raw('count(*)'), 'snark_level');

        return array_map(fn (int $level) => (float) ($counts[$level] ?? 0) / $total, [0, 1, 2]);
    }

    public function groups(): int
    {
        return CareGroup::count();
    }

    /** 最近 [$days] 天（到 [$until]）每天的活跃、新装、决策卡点开率、晒卡率，旧的在前 */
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
                'card_rate' => $this->rate('card_opened', $d),
                'share_rate' => $this->rate('card_shared', $d),
            ];
        }

        return $rows;
    }

    private function installsWith(string $event, string $date): int
    {
        return AnalyticsEvent::where('event', $event)->where('date', $date)->distinct()->count('install');
    }

    /** 每台手机第一次打开的日子 */
    private function firstOpens()
    {
        return AnalyticsEvent::query()->where('event', 'open')->groupBy('install')->select('install', DB::raw('MIN(date) as first'));
    }
}
