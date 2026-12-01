<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Push\PushGateway;
use App\Services\RainSoon;
use App\Services\WeatherService;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Cache;

/**
 * 变天临时提醒（2026-12-01，需求文档 P1“未来 1 小时内将下雨时提醒”）：每 10 分钟跑一次，
 * 看开着提醒的用户常驻城市的分钟级降水，一小时内要开始下（现在还没下）就推一次。
 * 同一个人 3 小时内只推一次、一天最多 2 次，本地 7:00–21:59 才推。
 * 正文照登和风给的那句描述（比如“25分钟后开始下雨”），不改写
 */
class SendRainSoon extends Command
{
    protected $signature = 'weather:rain-soon';

    protected $description = '常驻城市快下雨时提醒一次';

    public function handle(WeatherService $weather, PushGateway $push): int
    {
        $cfg = config('weather.rain_soon');
        $sent = 0;

        User::where('rain_alert_on', true)
            ->whereNotNull('push_token')
            ->whereHas('homeCity', fn ($q) => $q->whereNull('expires_at'))
            ->with('homeCity')
            ->chunkById(500, function ($users) use (&$sent, $cfg, $weather, $push) {
                foreach ($users as $user) {
                    $local = now($user->timezone ?: 'Asia/Shanghai');
                    [$from, $to] = $cfg['hours'];
                    if ($local->hour < $from || $local->hour > $to || Cache::has("rain_soon:cool:{$user->id}")) {
                        continue;
                    }
                    $countKey = "rain_soon:count:{$user->id}:".$local->toDateString();
                    if ((int) Cache::get($countKey, 0) >= $cfg['daily_cap']) {
                        continue;
                    }

                    try {
                        $minutely = $weather->minutely($user->homeCity->location_id);
                    } catch (\RuntimeException) {
                        continue;
                    }
                    $soon = RainSoon::detect($minutely['items'], $cfg);
                    if ($soon === null) {
                        continue;
                    }

                    $what = $soon['type'] === 'snow' ? '雪' : '雨';
                    $title = "{$user->homeCity->name}大约 {$soon['minutes']} 分钟后下{$what}";
                    $body = $minutely['summary'] !== '' ? $minutely['summary'] : '出门记得带伞';
                    $push->send($user, $title, $body, ['type' => 'rain_soon', 'location_id' => $user->homeCity->location_id]);

                    Cache::put("rain_soon:cool:{$user->id}", true, now()->addHours($cfg['cooldown_hours']));
                    Cache::put($countKey, (int) Cache::get($countKey, 0) + 1, now()->addDay());
                    $sent++;
                }
            });

        $this->info("sent {$sent}");

        return self::SUCCESS;
    }
}
