<?php

namespace App\Console\Commands;

use App\Models\AlertPush;
use App\Models\User;
use App\Models\UserCity;
use App\Services\PushService;
use App\Services\WeatherService;
use App\Support\PushChannels;
use App\Support\Warnings;
use Illuminate\Console\Command;
use Series\Push\PushMessage;

/**
 * 预警推送：每 5 分钟查一次大家常驻城市的预警，新出现的黄色及以上预警（就是严肃模式那几种），
 * 给开着“预警推送”、登记了手机的人推一次。
 * - 标题照登预警原文的标题，正文写发布单位和发布时间，不改写、不吐槽；点开看那个城市（严肃模式里有全文）；
 * - 同一条预警只给同一个人推一次（alert_pushes）。预警更新时和风会换一个编号、写明替换了哪条：
 *   升级了（黄 → 橙）再推，颜色没变、降级了只记下、不再推；
 * - 预警不受 22:00–07:00 免打扰的限制（和关心群的预警话题一样）；
 * - 同城的人共用一次查询（预警按城市缓存 5 分钟）。查不到的城市这次跳过，下次再查。
 */
class SendWeatherAlerts extends Command
{
    protected $signature = 'weather:alerts';

    protected $description = '把常驻城市新出现的黄色及以上预警推给开着预警推送的人';

    /** 预警推送几个小时没送到就不送了 */
    public const TTL = 6 * 3600;

    public function handle(WeatherService $weather, PushService $push): int
    {
        $wantsAlerts = fn ($q) => $q->where('alert_push_on', true)->whereHas('pushDevices');
        $locations = UserCity::where('is_home', true)
            ->whereHas('user', $wantsAlerts)
            ->distinct()
            ->orderBy('location_id')
            ->pluck('location_id');

        $sent = 0;
        foreach ($locations as $locationId) {
            try {
                $serious = array_values(array_filter($weather->currentWarnings($locationId), fn (array $w) => Warnings::isSerious($w)));
            } catch (\RuntimeException) {
                continue;
            }
            if ($serious === []) {
                continue;
            }

            $users = User::where($wantsAlerts)
                ->whereHas('homeCity', fn ($q) => $q->where('location_id', $locationId))
                ->with('homeCity')
                ->get();
            foreach ($users as $user) {
                foreach ($serious as $w) {
                    if (! $this->claim($user, $locationId, $w)) {
                        continue;
                    }
                    if ($push->toUser($user, self::message($w, $locationId)) > 0) {
                        $sent++;
                    }
                }
            }
        }

        $this->info("sent {$sent}");

        return self::SUCCESS;
    }

    /**
     * 记下这条预警给这个人处理过；返回要不要推。
     * 推过的不再推；它替换掉的旧预警推过的，只有升级了才推（没升级的也记下，以后再更新时拿它比）
     */
    private function claim(User $user, string $locationId, array $w): bool
    {
        if (AlertPush::where('user_id', $user->id)->where('warning_id', $w['id'])->exists()) {
            return false;
        }

        $replaced = AlertPush::where('user_id', $user->id)->whereIn('warning_id', $w['supersedes'] ?? [])->pluck('color');
        $worst = $replaced->map(fn (string $c) => Warnings::rank($c))->max();

        AlertPush::create(['user_id' => $user->id, 'location_id' => $locationId, 'warning_id' => $w['id'], 'color' => $w['color']]);

        return $worst === null || Warnings::rank($w['color']) > $worst;
    }

    public static function message(array $w, string $locationId): PushMessage
    {
        return new PushMessage(
            title: Warnings::title($w),
            body: Warnings::issued($w).'，点开看原文和防御指南',
            data: ['type' => 'alert', 'location_id' => $locationId],
            channel: PushChannels::ALERT,
            collapseKey: 'alert-'.$w['id'],
            ttlSeconds: self::TTL,
        );
    }
}
