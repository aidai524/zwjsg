<?php

namespace App\Services;

/**
 * 全国鬼天气榜的“鬼值”（纯函数）：只按官方实况、预报和预警加分，理由也是照着数据写的，不改写结论。
 * 阈值和分数在 config/weather.php 的 board.score
 */
final class GhostScore
{
    /**
     * @param  array{now:array, daily:array, warnings:array}  $snap
     * @param  int|null  $yesterdayMax  昨天这个城市的最高温（上一次打分时记下的）
     * @return array{0:int, 1:list<string>} 鬼值和理由（按分数从高到低，最多 3 条）
     */
    public static function score(array $snap, ?int $yesterdayMax = null): array
    {
        $s = config('weather.board.score');
        $today = array_values($snap['daily'])[0] ?? null;
        if (! $today) {
            return [0, []];
        }
        $parts = [];

        $range = $today['temp_max'] - $today['temp_min'];
        if ($range >= $s['range_from']) {
            $parts[] = [($range - $s['range_from'] + 2) * 2, "一天温差 {$range}°"];
        }
        if ($yesterdayMax !== null) {
            $swing = $today['temp_max'] - $yesterdayMax;
            if (abs($swing) >= $s['swing_from']) {
                $parts[] = [(abs($swing) - $s['swing_from'] + 2) * 3, '最高温比昨天'.($swing > 0 ? '升' : '降').' '.abs($swing).'°'];
            }
        }
        if ($today['temp_max'] >= $s['heat_from']) {
            $parts[] = [($today['temp_max'] - $s['heat_from'] + 2) * 4, "最高 {$today['temp_max']}°"];
        }
        if ($today['temp_min'] <= $s['cold_from']) {
            $parts[] = [($s['cold_from'] - $today['temp_min'] + 2) * 2, "最低 {$today['temp_min']}°"];
        }
        if ($today['precip'] >= $s['precip_from']) {
            $parts[] = [(int) min(40, round($today['precip'] / 2)), '降水 '.round($today['precip']).' 毫米'];
        }
        if ($today['wind_scale'] >= $s['wind_from']) {
            $parts[] = [($today['wind_scale'] - $s['wind_from'] + 1) * 6, "风力 {$today['wind_scale']} 级"];
        }
        $phenomenon = self::phenomenon([$snap['now']['icon'] ?? null, $today['icon_day'], $today['icon_night']]);
        if ($phenomenon) {
            $parts[] = $phenomenon;
        }
        // 预警：每条按颜色加分，理由写官方的预警名称（比如“暴雨橙色预警”）
        foreach ($snap['warnings'] as $w) {
            $points = $s['warning'][$w['color']] ?? 0;
            if ($points > 0) {
                $parts[] = [$points, $w['type_name'].self::colorName($w['color']).'预警'];
            }
        }

        usort($parts, fn ($a, $b) => $b[0] <=> $a[0]);

        return [(int) array_sum(array_column($parts, 0)), array_slice(array_column($parts, 1), 0, 3)];
    }

    /** 今天最“鬼”的一种天气现象（实况、白天、夜间里挑分最高的），理由用官方的叫法 */
    private static function phenomenon(array $icons): ?array
    {
        $table = [
            [[507, 508], 20, '沙尘暴'],
            [[304], 20, '冰雹'],
            [[310, 311, 312, 316, 317, 318], 15, '暴雨'],
            [[402, 403, 409, 410], 15, '大雪'],
            [[503, 504], 10, '扬沙浮尘'],
            [[511, 512, 513], 10, '重度霾'],
            [[302, 303], 8, '雷阵雨'],
            [[509, 510, 514, 515], 8, '大雾'],
            [[313, 404, 405, 406, 456], 6, '雨夹雪'],
        ];
        foreach ($table as [$codes, $points, $name]) {
            foreach ($icons as $icon) {
                if ($icon !== null && in_array($icon, $codes, true)) {
                    return [$points, $name];
                }
            }
        }

        return null;
    }

    private static function colorName(string $color): string
    {
        return ['Yellow' => '黄色', 'Orange' => '橙色', 'Red' => '红色'][$color] ?? '';
    }
}
