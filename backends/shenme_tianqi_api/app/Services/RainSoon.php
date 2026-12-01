<?php

namespace App\Services;

/**
 * 变天临时提醒的判断（纯函数）：分钟级降水里，前 10 分钟都没下、接下来一小时内开始下，就是“要下了”。
 * 正在下的不提醒（用户已经知道了），阈值在 config/weather.php 的 rain_soon
 */
final class RainSoon
{
    /**
     * @param  list<array{time:string, precip:float, type:string}>  $items  每 5 分钟一格，从现在开始
     * @return array{minutes:int, type:string}|null 再过几分钟开始下、下雨还是下雪
     */
    public static function detect(array $items, array $cfg): ?array
    {
        $step = 5;
        $dry = intdiv($cfg['dry_minutes'] + $step - 1, $step);
        $last = intdiv($cfg['within_minutes'], $step);
        if (count($items) <= $dry) {
            return null;
        }

        foreach (array_slice($items, 0, $dry) as $m) {
            if ($m['precip'] >= $cfg['min_precip']) {
                return null;
            }
        }
        foreach (array_slice($items, $dry, $last - $dry + 1, true) as $i => $m) {
            if ($m['precip'] >= $cfg['min_precip']) {
                return ['minutes' => $i * $step, 'type' => $m['type'] === 'snow' ? 'snow' : 'rain'];
            }
        }

        return null;
    }
}
