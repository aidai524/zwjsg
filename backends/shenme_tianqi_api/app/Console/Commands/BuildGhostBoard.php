<?php

namespace App\Console\Commands;

use App\Models\BoardDay;
use App\Services\GhostScore;
use App\Services\WeatherInterpreter;
use App\Services\WeatherService;
use Illuminate\Console\Command;

/**
 * 全国鬼天气榜（2026-12-01）：给 config/weather.php 的 board.cities 打“鬼值”，前 10 名上榜。
 * 每天早上跑一次（同一天再跑就覆盖）；每个城市三个接口（实况、每日预报、预警），和首页共用缓存。
 * 只用官方数据，理由照着数据写，不改写预报结论
 */
class BuildGhostBoard extends Command
{
    protected $signature = 'weather:board';

    protected $description = '算今天的全国鬼天气榜';

    public function handle(WeatherService $weather, WeatherInterpreter $interpreter): int
    {
        $today = now('Asia/Shanghai');
        $date = $today->toDateString();
        $yesterdayMax = BoardDay::where('date', $today->subDay()->toDateString())->pluck('temp_max', 'location_id');
        $banner = config('weather.banner_colors');
        $rows = [];

        foreach (config('weather.board.cities') as [$name, $adm]) {
            try {
                $city = $weather->findCity($name, $adm);
                if ($city === null) {
                    $this->warn("找不到 {$name}（{$adm}）");

                    continue;
                }
                $snap = $weather->boardSnapshot($city['location_id']);
            } catch (\RuntimeException $e) {
                $this->warn("{$name}：{$e->getMessage()}");

                continue;
            }
            $day = array_values($snap['daily'])[0] ?? null;
            if ($day === null) {
                continue;
            }

            [$score, $reasons] = GhostScore::score($snap, $yesterdayMax[$city['location_id']] ?? null);
            $serious = collect($snap['warnings'])->contains(fn ($w) => ! in_array($w['color'], $banner, true));
            $rows[] = [
                'location_id' => $city['location_id'],
                'name' => $city['name'],
                'adm' => $city['adm'],
                'score' => min(65535, $score),
                'reasons' => $reasons,
                'temp_max' => $day['temp_max'],
                'temp_min' => $day['temp_min'],
                'text' => mb_substr($snap['now']['text'], 0, 32),
                // 和首页一样的形象：有黄色及以上预警时举伞
                'cond' => $serious ? 'serious' : $interpreter->cond($snap['now'], $city['adm'], $date),
                'outfit' => $interpreter->outfit($snap['now']['feels_like'])['key'],
                'attributions' => $snap['attributions'],
            ];
        }

        usort($rows, fn ($a, $b) => $b['score'] <=> $a['score']);
        $top = config('weather.board.top');
        foreach ($rows as $i => $row) {
            BoardDay::updateOrCreate(
                ['date' => $date, 'location_id' => $row['location_id']],
                [...$row, 'rank' => $i < $top && $row['score'] > 0 ? $i + 1 : null],
            );
        }
        // 只留 30 天
        BoardDay::where('date', '<', $today->subDays(30)->toDateString())->delete();

        $this->info('scored '.count($rows));

        return self::SUCCESS;
    }
}
