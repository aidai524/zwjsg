<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\PushService;
use App\Services\QuipPicker;
use App\Services\WeatherInterpreter;
use App\Services\WeatherService;
use App\Support\PushChannels;
use App\Support\TempUnit;
use App\Support\Warnings;
use Carbon\CarbonImmutable;
use Carbon\CarbonInterface;
use DateTimeImmutable;
use DateTimeZone;
use Illuminate\Console\Command;
use Series\Push\PushMessage;

/**
 * 早安播报：每分钟跑一次，找出本地时间刚好到点的人，按常驻城市推一条“广州 20° · 伞：带 · 秋裤：不穿”+ 一句吐槽。
 * - 严肃模式只推预警原文的标题和发布单位、时间，不吐槽；
 * - 同城的人共用一次天气（按城市分批，天气本来也按城市缓存）；
 * - 一天最多推一次（改了推送时间也不会再推一遍）；
 * - 不打扰：连续 7 天没打开 App 的，改成每周一次（距上一次早安播报满 7 天才推），打开 App 后第二天恢复每天推；
 * - 没登记手机（没登录过、没开通知）的人不推。
 */
class SendMorningBrief extends Command
{
    protected $signature = 'weather:morning';

    protected $description = '给到点的用户推送早安天气';

    /** 连续这么多天没打开 App，早安播报改成每周一次 */
    public const QUIET_AFTER_DAYS = 7;

    /** 每周一次：距上一次早安播报满这么多天 */
    public const WEEKLY_EVERY_DAYS = 7;

    /** 早安播报几个小时没送到就不送了（午后再收到“今天带伞”没意义） */
    public const TTL = 3 * 3600;

    public function handle(WeatherService $weather, WeatherInterpreter $interpreter, QuipPicker $quips, PushService $push): int
    {
        $now = CarbonImmutable::now();
        $due = collect();

        User::where('morning_push_on', true)
            ->whereHas('homeCity')
            ->whereHas('pushDevices')
            ->with('homeCity')
            ->chunkById(500, function ($users) use ($now, $due) {
                foreach ($users as $user) {
                    if (self::isDue($user, $now)) {
                        $due->push($user);
                    }
                }
            });

        $sent = 0;
        foreach ($due->groupBy(fn (User $u) => $u->homeCity->location_id) as $locationId => $users) {
            try {
                $snap = $weather->snapshot((string) $locationId);
            } catch (\RuntimeException) {
                continue; // 和风连不上：这一分钟的人今天就不推了，不能推没数据的天气
            }
            foreach ($users as $user) {
                $message = self::message($user, $snap, $interpreter, $quips);
                if ($push->toUser($user, $message) > 0) {
                    $sent++;
                }
                $sentOn = $now->setTimezone($user->timezone)->toDateString();
                User::withoutTimestamps(fn () => $user->forceFill(['morning_sent_on' => $sentOn])->save());
            }
        }

        $this->info("sent {$sent}");

        return self::SUCCESS;
    }

    /** 这个人现在该不该推：本地时间刚好是设的时间、今天还没推过；连续 7 天没打开 App 的，距上次推满 7 天才推 */
    public static function isDue(User $user, CarbonInterface $now): bool
    {
        $local = CarbonImmutable::instance($now)->setTimezone($user->timezone);
        $at = substr((string) ($local->isWeekend() ? $user->morning_push_weekend : $user->morning_push_weekday), 0, 5);
        if ($local->format('H:i') !== $at) {
            return false;
        }

        $today = $local->toDateString();
        $sentOn = $user->morning_sent_on;
        if ($sentOn === $today) {
            return false;
        }
        if (! self::isQuiet($user, $today)) {
            return true;
        }

        return $sentOn === null || self::daysBetween($sentOn, $today) >= self::WEEKLY_EVERY_DAYS;
    }

    /** 连续 7 天没打开 App 了（最近一次打开在 7 天前或更早）。没记录的（老数据）当成刚打开过 */
    public static function isQuiet(User $user, string $today): bool
    {
        $opened = $user->last_opened_on;

        return $opened !== null && self::daysBetween($opened, $today) >= self::QUIET_AFTER_DAYS;
    }

    /** 两个 Y-m-d 之间差几天（$to 比 $from 晚为正） */
    public static function daysBetween(string $from, string $to): int
    {
        $utc = new DateTimeZone('UTC');
        $diff = (new DateTimeImmutable(substr($from, 0, 10), $utc))->diff(new DateTimeImmutable(substr($to, 0, 10), $utc));

        return $diff->invert ? -$diff->days : $diff->days;
    }

    public static function message(User $user, array $snap, WeatherInterpreter $interpreter, QuipPicker $quips): PushMessage
    {
        $city = $user->homeCity;
        $unit = $user->temp_unit ?? TempUnit::CELSIUS;
        $view = $interpreter->interpret($snap, $city->adm, $unit);
        $data = ['type' => 'morning', 'location_id' => $city->location_id];

        if ($view['serious']) {
            // 严肃模式：预警原文的标题，写明发布单位和时间，不吐槽
            $w = $view['serious_warnings'][0];

            return new PushMessage(
                title: Warnings::title($w),
                body: Warnings::issued($w).'，点开看原文',
                data: $data,
                channel: PushChannels::MORNING,
                collapseKey: 'morning',
                ttlSeconds: self::TTL,
            );
        }

        $d = $view['decisions'];
        $temp = TempUnit::deg($snap['now']['temp'], $unit);

        return new PushMessage(
            title: "{$city->name} {$temp} · 伞：{$d['umbrella']['label']} · 秋裤：{$d['long_johns']['label']}",
            body: $quips->pick($view['quip_trigger'], $user->snark_level, 'u'.$user->id) ?? $view['outfit']['label'],
            data: $data,
            channel: PushChannels::MORNING,
            // 通知栏里只留最新的一条早安播报
            collapseKey: 'morning',
            ttlSeconds: self::TTL,
        );
    }
}
