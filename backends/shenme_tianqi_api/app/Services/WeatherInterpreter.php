<?php

namespace App\Services;

use App\Support\TempUnit;
use Carbon\CarbonImmutable;

/**
 * 把天气快照翻译成玩法结论：形象状态、穿衣档、严肃模式、六张决策卡、吐槽触发、关心话题、节气、图鉴。
 * 纯函数，不访问网络和数据库，方便测试。规则阈值都在 config/weather.php。
 * 规则一律按摄氏度判断；$unit 只决定句子里的温度怎么写（见 TempUnit）。
 */
class WeatherInterpreter
{
    public function interpret(array $snap, ?string $adm = null, string $unit = TempUnit::CELSIUS): array
    {
        $now = $snap['now'];
        $daily = array_values($snap['daily']);
        [$targetIdx, $hours] = $this->targetDay($snap['hourly'], $daily);
        $target = $daily[$targetIdx] ?? null;

        $warnings = $snap['warnings'] ?? [];
        $bannerColors = config('weather.banner_colors');
        $seriousWarnings = array_values(array_filter($warnings, fn ($w) => ! in_array($w['color'], $bannerColors, true)));
        $serious = $seriousWarnings !== [];

        $outfit = $this->outfit($now['feels_like']);
        $cond = $serious ? 'serious' : $this->cond($now, $adm, $target['date'] ?? null);

        $decisions = [
            'umbrella' => $this->umbrella($hours, $target),
            'long_johns' => $this->longJohns($now, $target, $targetIdx === 0, $unit),
            'car_wash' => $this->carWash($daily, $targetIdx),
            'laundry' => $this->laundry($hours, $target),
            // 2026-12-01 加的两张，看的是“接下来”，不跟着 decisions_for 那天走
            'commute' => $this->commute($snap['hourly']),
            'running' => $this->running($now, $snap['hourly'], $snap['air'] ?? null, $unit),
        ];

        return [
            // 句子里的温度用的单位；数字字段仍是摄氏度
            'unit' => $unit,
            'cond' => $cond,
            'outfit' => $outfit,
            'serious' => $serious,
            // 严肃模式：原文照登所有黄色及以上预警；否则只把低级别预警放横幅
            'serious_warnings' => $seriousWarnings,
            'banner_warnings' => $serious ? [] : $warnings,
            'decisions' => $decisions,
            'decisions_for' => $target['date'] ?? null,
            'quip_trigger' => $serious ? null : $this->quipTrigger($cond, $outfit['key']),
            'care_topic' => $this->careTopic($cond, $outfit['key'], $decisions['umbrella']['verdict']),
            // 节气那天形象手里拿着节气的小东西；严肃模式不玩
            'solar_term' => $serious ? null : $this->solarTerm(),
            // 这个天气能解锁图鉴里的哪几项（App 只在常驻城市、临时城市解锁；严肃模式照样记，只是不弹庆祝）
            'dex' => $this->dex($snap, $adm),
        ];
    }

    public function outfit(int $feelsLike): array
    {
        foreach (config('weather.outfit_bands') as $band) {
            if ($feelsLike >= $band['min']) {
                return ['key' => $band['key'], 'label' => $band['label'], 'feels_like' => $feelsLike];
            }
        }

        $last = last(config('weather.outfit_bands'));

        return ['key' => $last['key'], 'label' => $last['label'], 'feels_like' => $feelsLike];
    }

    public function iconCond(int $icon): ?string
    {
        foreach (config('weather.icon_cond') as $rule) {
            if (isset($rule['codes']) && in_array($icon, $rule['codes'], true)) {
                return $rule['cond'];
            }
            if (isset($rule['range']) && $icon >= $rule['range'][0] && $icon <= $rule['range'][1]) {
                return $rule['cond'];
            }
        }

        return null;
    }

    public function cond(array $now, ?string $adm, ?string $date): string
    {
        $cond = $this->iconCond($now['icon']) ?? 'cloudy';

        if (in_array($cond, ['sunny', 'cloudy'], true) && $now['wind_scale'] >= config('weather.wind_scale_cond')) {
            return 'wind';
        }

        $humid = config('weather.humid');
        $month = $date ? (int) substr($date, 5, 2) : (int) now()->month;
        // 回南天常常带着雾，雾也算
        if (in_array($cond, ['sunny', 'cloudy', 'light_rain', 'smog', 'fog'], true)
            && $adm && in_array($adm, $humid['adm'], true)
            && in_array($month, $humid['months'], true)
            && $now['humidity'] >= $humid['min_humidity']) {
            return 'humid';
        }

        return $cond;
    }

    /**
     * 决策针对哪一天：当天 22 点前看今天剩下的时段，过了就看明天。
     *
     * @return array{0:int, 1:array}
     */
    private function targetDay(array $hourly, array $daily): array
    {
        [$from, $to] = config('weather.decisions.umbrella.hours');

        foreach ([0, 1] as $idx) {
            $date = $daily[$idx]['date'] ?? null;
            if (! $date) {
                break;
            }
            $hours = array_values(array_filter($hourly, function ($h) use ($date, $from, $to) {
                $t = CarbonImmutable::parse($h['time']);

                // 预报时间自带时区偏移，取当地小时
                return $t->format('Y-m-d') === $date && $t->hour >= $from && $t->hour <= $to;
            }));
            if ($hours !== []) {
                return [$idx, $hours];
            }
        }

        return [0, []];
    }

    private function isRainIcon(int $icon): bool
    {
        [$lo, $hi] = config('weather.rain_icons');

        return ($icon >= $lo && $icon <= $hi) || ($icon >= 400 && $icon <= 499);
    }

    private function umbrella(array $hours, ?array $target): array
    {
        $cfg = config('weather.decisions.umbrella');
        $peak = null;
        foreach ($hours as $h) {
            $pop = $h['pop'] ?? ($this->isRainIcon($h['icon']) ? 100 : 0);
            if ($peak === null || $pop > $peak['pop']) {
                $peak = ['pop' => $pop, 'hour' => CarbonImmutable::parse($h['time'])->hour];
            }
        }

        if ($peak === null && $target) {
            // 没有逐小时数据时，退回用日预报
            $rainy = $this->isRainIcon($target['icon_day']) || $target['precip'] > 0;
            $peak = ['pop' => $rainy ? 60 : 0, 'hour' => null];
        }
        $peak ??= ['pop' => 0, 'hour' => null];

        $at = $peak['hour'] !== null ? "{$peak['hour']}点前后" : '今天';

        if ($peak['pop'] >= $cfg['take_pop']) {
            return ['verdict' => 'take', 'label' => '带', 'reason' => "{$at}降水概率 {$peak['pop']}%", 'pop' => $peak['pop'], 'hour' => $peak['hour']];
        }
        if ($peak['pop'] >= $cfg['maybe_pop']) {
            return ['verdict' => 'maybe', 'label' => '随便', 'reason' => "{$at}降水概率 {$peak['pop']}%，看心情", 'pop' => $peak['pop'], 'hour' => $peak['hour']];
        }
        if ($target && $target['uv_index'] >= $cfg['sun_uv']) {
            return ['verdict' => 'sun', 'label' => '带（防晒）', 'reason' => "紫外线指数 {$target['uv_index']}，打伞防晒", 'pop' => $peak['pop'], 'hour' => null];
        }

        return ['verdict' => 'no', 'label' => '不带', 'reason' => '不会下雨', 'pop' => $peak['pop'], 'hour' => null];
    }

    private function longJohns(array $now, ?array $target, bool $isToday, string $unit): array
    {
        $min = $target['temp_min'] ?? $now['feels_like'];
        if ($isToday) {
            $min = min($min, $now['feels_like']);
        }
        $wear = $min < config('weather.decisions.long_johns.feels_below');

        return [
            'verdict' => $wear ? 'yes' : 'no',
            'label' => $wear ? '穿' : '不用',
            'reason' => '最低体感约 '.TempUnit::deg($min, $unit),
            'min_feels' => $min,
        ];
    }

    private function carWash(array $daily, int $from): array
    {
        $days = config('weather.decisions.car_wash.dry_days');
        $window = array_slice($daily, $from, $days);
        $dust = config('weather.dust_icons');

        foreach ($window as $i => $d) {
            $wet = $this->isRainIcon($d['icon_day']) || $this->isRainIcon($d['icon_night']) || $d['precip'] > 0;
            $dusty = in_array($d['icon_day'], $dust, true) || in_array($d['icon_night'], $dust, true);
            if ($wet || $dusty) {
                $when = $i === 0 ? '今天' : ($i === 1 ? '明天' : '后天');

                return ['verdict' => 'no', 'label' => '别洗', 'reason' => $when.($wet ? '有雨' : '有沙尘')];
            }
        }

        if (count($window) < $days) {
            return ['verdict' => 'no', 'label' => '再等等', 'reason' => '预报天数不够'];
        }

        return ['verdict' => 'yes', 'label' => '洗', 'reason' => "未来 {$days} 天无雨"];
    }

    private function laundry(array $hours, ?array $target): array
    {
        $cfg = config('weather.decisions.laundry');
        [$from, $to] = $cfg['hours'];
        $day = array_values(array_filter($hours, function ($h) use ($from, $to) {
            $hour = CarbonImmutable::parse($h['time'])->hour;

            return $hour >= $from && $hour <= $to;
        }));

        if ($day !== []) {
            $rain = (bool) array_filter($day, fn ($h) => $this->isRainIcon($h['icon']) || ($h['pop'] ?? 0) >= 50);
            $humidity = (int) round(array_sum(array_column($day, 'humidity')) / count($day));
            $wind = max(array_column($day, 'wind_scale'));
        } elseif ($target) {
            $rain = $this->isRainIcon($target['icon_day']) || $target['precip'] > 0;
            $humidity = $target['humidity'];
            $wind = $target['wind_scale'];
        } else {
            return ['verdict' => 'no', 'label' => '别晾', 'reason' => '暂无预报'];
        }

        if ($rain) {
            return ['verdict' => 'no', 'label' => '别晾', 'reason' => '白天有雨'];
        }
        if ($wind >= $cfg['max_wind_scale']) {
            return ['verdict' => 'no', 'label' => '别晾', 'reason' => "风力 {$wind} 级，会被吹跑"];
        }
        if ($humidity >= $cfg['max_humidity']) {
            return ['verdict' => 'no', 'label' => '别晾', 'reason' => "湿度 {$humidity}%，干不了"];
        }

        return ['verdict' => 'yes', 'label' => '晾', 'reason' => "湿度 {$humidity}%，白天无雨"];
    }

    /**
     * 通勤：接下来的第一个早晚高峰会不会下雨下雪、看不清路、风太大。
     * 理由按影响大小挑一条：雨雪 → 雾、沙尘、重度霾 → 大风。
     */
    private function commute(array $hourly): array
    {
        $cfg = config('weather.decisions.commute');
        $peak = $this->nextPeak($hourly, $cfg['windows']);
        if ($peak === []) {
            return ['verdict' => 'ok', 'label' => '照常', 'reason' => '暂无预报'];
        }
        $when = $this->peakName(CarbonImmutable::parse($peak[0]['time']));
        $early = fn (array $h, string $why) => [
            'verdict' => 'early',
            'label' => '早点走',
            'reason' => $when.CarbonImmutable::parse($h['time'])->hour."点{$why}",
            'hour' => CarbonImmutable::parse($h['time'])->hour,
        ];

        foreach ($peak as $h) {
            $pop = $h['pop'] ?? 0;
            if ($pop >= $cfg['rain_pop']) {
                return $early($h, "降水概率 {$pop}%");
            }
            if ($this->isRainIcon($h['icon'])) {
                return $early($h, "有{$h['text']}");
            }
        }
        $murky = array_merge(config('weather.fog_icons'), config('weather.dust_icons'), config('weather.haze_icons'));
        foreach ($peak as $h) {
            if (in_array($h['icon'], $murky, true)) {
                return $early($h, "有{$h['text']}");
            }
        }
        foreach ($peak as $h) {
            if ($h['wind_scale'] >= $cfg['wind_scale']) {
                return $early($h, "风力 {$h['wind_scale']} 级");
            }
        }

        return ['verdict' => 'ok', 'label' => '照常', 'reason' => "{$when}高峰天气正常"];
    }

    /** 逐小时预报（从现在开始）里，接下来第一段落在早晚高峰里的那几个小时 */
    private function nextPeak(array $hourly, array $windows): array
    {
        $peak = [];
        $key = null;
        foreach ($hourly as $h) {
            $t = CarbonImmutable::parse($h['time']);
            $in = null;
            foreach ($windows as $i => [$from, $to]) {
                if ($t->hour >= $from && $t->hour <= $to) {
                    $in = $t->format('Y-m-d').'/'.$i;
                    break;
                }
            }
            if ($in === null) {
                if ($peak !== []) {
                    break;
                }

                continue;
            }
            if ($key !== null && $in !== $key) {
                break;
            }
            $key = $in;
            $peak[] = $h;
        }

        return $peak;
    }

    /** “今早”“今晚”“明早”“明晚”：预报时间自带时区，按那个时区的今天算 */
    private function peakName(CarbonImmutable $t): string
    {
        $today = CarbonImmutable::now($t->getTimezone());
        $day = match ($t->toDateString()) {
            $today->toDateString() => '今',
            $today->addDay()->toDateString() => '明',
            default => '',
        };

        return $day.($t->hour < 12 ? '早' : '晚');
    }

    /** 跑步：现在和接下来两小时能不能在外面跑 */
    private function running(array $now, array $hourly, ?array $air, string $unit): array
    {
        $cfg = config('weather.decisions.running');
        $no = fn (string $why) => ['verdict' => 'no', 'label' => '别跑', 'reason' => $why];

        if (in_array($this->iconCond($now['icon']), ['thunder', 'hail'], true)) {
            return $no("外面{$now['text']}，别出去");
        }
        if ($this->isRainIcon($now['icon'])) {
            return $no("外面正在下{$now['text']}");
        }
        foreach (array_slice($hourly, 0, $cfg['look_hours']) as $h) {
            if ($this->isRainIcon($h['icon']) || ($h['pop'] ?? 0) >= $cfg['rain_pop']) {
                return $no(CarbonImmutable::parse($h['time'])->hour.'点前后可能下雨');
            }
        }
        $aqi = $air['aqi'] ?? null;
        if ($aqi !== null && $aqi > $cfg['max_aqi']) {
            return $no("空气质量指数 {$aqi}，换室内吧");
        }
        if (in_array($now['icon'], config('weather.dust_icons'), true)) {
            return $no("外面有{$now['text']}");
        }
        $feels = TempUnit::deg($now['feels_like'], $unit);
        if ($now['feels_like'] >= $cfg['max_feels']) {
            return $no("体感 {$feels}，太热了");
        }
        if ($now['feels_like'] <= $cfg['min_feels']) {
            return $no("体感 {$feels}，太冷了");
        }
        if ($now['wind_scale'] >= $cfg['max_wind_scale']) {
            return $no("风力 {$now['wind_scale']} 级，跑不动");
        }

        return ['verdict' => 'yes', 'label' => '跑', 'reason' => "体感 {$feels}".($aqi === null ? '' : '，空气'.($air['category'] ?? ''))];
    }

    /** 今天（北京时间）是不是节气：是的话给节气的名字，见 config/weather.php 的 solar_terms */
    public function solarTerm(?CarbonImmutable $today = null): ?string
    {
        $today ??= CarbonImmutable::now('Asia/Shanghai');

        return config("weather.solar_terms.{$today->year}", [])[$today->format('m-d')] ?? null;
    }

    /**
     * 这个天气能解锁图鉴里的哪几项（config/weather.php 的 dex）。
     * 天气现象看实况（正在下才算经历过），温度、降水看今天的预报，台风、寒潮看生效中的预警。
     *
     * @return list<string>
     */
    public function dex(array $snap, ?string $adm = null): array
    {
        $r = config('weather.dex_rules');
        $now = $snap['now'];
        $daily = array_values($snap['daily']);
        $today = $daily[0] ?? null;
        $icon = $now['icon'];
        $cond = $this->iconCond($icon);
        $aqi = $snap['air']['aqi'] ?? null;
        $keys = [];

        if ($cond === 'snow') {
            $keys[] = 'first_snow';
        }
        if (in_array($cond, ['thunder', 'hail'], true)) {
            $keys[] = 'thunder';
        }
        if (in_array($icon, $r['rainstorm_icons'], true) || ($today['precip'] ?? 0) >= $r['rainstorm_precip']) {
            $keys[] = 'rainstorm';
        }
        if ($cond === 'hail') {
            $keys[] = 'hail';
        }
        if ($cond === 'sleet') {
            $keys[] = 'sleet';
        }
        foreach ($snap['warnings'] ?? [] as $w) {
            if (str_contains($w['type_name'] ?? '', '台风')) {
                $keys[] = 'typhoon';
            }
            if (str_contains($w['type_name'] ?? '', '寒潮')) {
                $keys[] = 'cold_wave';
            }
        }
        if ($today && $today['temp_max'] >= $r['heat_max']) {
            $keys[] = 'heat';
        }
        if ($today && $today['temp_min'] <= $r['frozen_min']) {
            $keys[] = 'frozen';
        }
        if ($now['temp'] >= $r['sauna_temp'] && $now['humidity'] >= $r['sauna_humidity']) {
            $keys[] = 'sauna';
        }
        if ($this->cond($now, $adm, $today['date'] ?? null) === 'humid') {
            $keys[] = 'huinan';
        }
        if ($today && in_array((int) substr($today['date'], 5, 2), $r['chunhan_months'], true)) {
            $next = array_slice($daily, 1, 3);
            if ($next !== [] && $today['temp_max'] - min(array_column($next, 'temp_max')) >= $r['chunhan_drop']) {
                $keys[] = 'chunhan';
            }
        }
        if ($today && $today['temp_max'] - $today['temp_min'] >= $r['four_seasons_range']) {
            $keys[] = 'four_seasons';
        }
        if ($now['wind_scale'] >= $r['gale_scale']) {
            $keys[] = 'gale';
        }
        if (in_array($icon, config('weather.fog_icons'), true)) {
            $keys[] = 'fog';
        }
        if (in_array($icon, config('weather.haze_icons'), true) || ($aqi !== null && $aqi > $r['smog_aqi'])) {
            $keys[] = 'smog';
        }
        if (in_array($icon, config('weather.dust_icons'), true)) {
            $keys[] = 'dust';
        }
        // 白天晴、少云、晴间多云，空气优
        if (in_array($icon, [100, 102, 103], true) && $aqi !== null && $aqi <= $r['blue_sky_aqi']) {
            $keys[] = 'blue_sky';
        }
        if ($today && $aqi !== null && $this->perfect($now, $snap['hourly'], $today['date'], $aqi, $r)) {
            $keys[] = 'perfect';
        }

        return array_values(array_unique($keys));
    }

    /** 神仙天气：体感 18–26°、空气良以上、风小、今天一直不下雨 */
    private function perfect(array $now, array $hourly, string $date, int $aqi, array $r): bool
    {
        [$lo, $hi] = $r['perfect_feels'];
        $pops = array_map(fn ($h) => $h['pop'] ?? 0, array_filter($hourly, fn ($h) => str_starts_with($h['time'], $date)));

        return $now['feels_like'] >= $lo && $now['feels_like'] <= $hi
            && $aqi <= $r['perfect_aqi']
            && $now['wind_scale'] <= $r['perfect_wind']
            && ! $this->isRainIcon($now['icon'])
            && ($pops === [] || max($pops) < $r['perfect_pop']);
    }

    private function quipTrigger(string $cond, string $outfitKey): string
    {
        $condTriggers = ['light_rain', 'heavy_rain', 'thunder', 'snow', 'wind', 'smog', 'dust', 'humid'];
        $alias = config('weather.quip_alias', []);

        return match (true) {
            in_array($cond, $condTriggers, true) => $cond,
            isset($alias[$cond]) => $alias[$cond],
            default => $outfitKey,
        };
    }

    /** 关心群里给这个人发提醒时，建议的话题；null 表示没什么好提醒的 */
    private function careTopic(string $cond, string $outfitKey, string $umbrella): ?string
    {
        return match (true) {
            $cond === 'serious' => 'alert',
            $cond === 'light_rain' => 'rain',
            in_array($cond, ['heavy_rain', 'thunder', 'snow', 'wind', 'smog', 'dust', 'hail', 'sleet', 'fog'], true) => $cond,
            $umbrella === 'take' => 'rain',
            in_array($outfitKey, ['cold', 'freezing'], true) => 'cold',
            $outfitKey === 'hot' => 'hot',
            $outfitKey === 'mild' && $cond === 'sunny' => 'nice',
            default => null,
        };
    }
}
