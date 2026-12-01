<?php

namespace App\Services;

use App\Models\Quip;
use Illuminate\Support\Facades\Cache;

/**
 * 从人工文案库（数据库 quips 表，审核通过的）挑一句吐槽。同一天同一触发条件固定一句（下拉刷新不乱跳），
 * 同一用户（或同一设备）7 天内尽量不重复。$adm 是城市所在的省份：不限省份的句子 + 这个省份专属的句子一起挑。
 */
class QuipPicker
{
    public function pick(?string $trigger, int $level, string $who, ?string $adm = null): ?string
    {
        if ($trigger === null) {
            return null;
        }

        $lines = $this->lines($trigger, $level, $adm) ?: $this->lines($trigger, 1, $adm);
        if ($lines === []) {
            return null;
        }

        $todayKey = 'quips:today:'.md5($who).":$trigger:$level:".now('Asia/Shanghai')->toDateString();
        if ($picked = Cache::get($todayKey)) {
            return $picked;
        }

        $key = 'quips:seen:'.md5($who);
        $seen = Cache::get($key, []);
        $fresh = array_values(array_diff($lines, $seen));
        $line = $fresh !== [] ? $fresh[array_rand($fresh)] : $lines[array_rand($lines)];

        // 只保留最近 50 条，7 天过期
        $seen = array_slice(array_values(array_unique([...$seen, $line])), -50);
        Cache::put($key, $seen, now()->addDays(config('weather.quip_no_repeat_days')));
        Cache::put($todayKey, $line, now('Asia/Shanghai')->endOfDay());

        return $line;
    }

    /** 能用的句子：审核通过的，不限省份的 + 这个省份专属的。文案库一改（Quip 的缓存版本号变了）就重新读 */
    private function lines(string $trigger, int $level, ?string $adm): array
    {
        $key = 'quips:lines:'.Quip::cacheVersion().":$trigger:$level:".md5((string) $adm);

        return Cache::remember($key, 3600, fn () => Quip::approved()
            ->where('trigger', $trigger)
            ->where('level', $level)
            ->where(fn ($q) => $q->whereNull('adm')->when($adm, fn ($q) => $q->orWhere('adm', $adm)))
            ->orderBy('id')
            ->pluck('text')
            ->all());
    }
}
