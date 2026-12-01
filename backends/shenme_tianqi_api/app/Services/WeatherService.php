<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;
use RuntimeException;

/**
 * 取天气并整理成统一的“快照”结构，分别缓存。
 * 同一城市的请求在缓存期内只打一次和风接口，控制调用量。
 */
class WeatherService
{
    public function __construct(private QWeatherClient $qw) {}

    public function searchCities(string $keyword): array
    {
        $keyword = trim($keyword);

        return Cache::remember('qw:geo:'.md5($keyword), config('weather.cache_ttl.geo'), function () use ($keyword) {
            return array_map(self::mapCity(...), $this->qw->cityLookup($keyword));
        });
    }

    /**
     * 定位：坐标反查所在的区县。坐标先四舍五入到 0.1°（约 10 公里，区县级）再查，
     * 不存、不写日志；同一格子的结果缓存起来，别人在附近定位时不再打和风接口。
     */
    public function locate(float $lat, float $lon): ?array
    {
        $location = sprintf('%.1f,%.1f', round($lon, 1), round($lat, 1)); // 和风是经度在前

        return Cache::remember('qw:locate:'.$location, config('weather.cache_ttl.geo'), function () use ($location) {
            $city = $this->qw->cityLookup($location)[0] ?? null;

            return $city ? self::mapCity($city) : null;
        });
    }

    /** 按名字和省份找城市（全国鬼天气榜的城市表用），找到的记一个月 */
    public function findCity(string $name, string $adm): ?array
    {
        return Cache::remember('qw:find:'.md5("$name|$adm"), 86400 * 30, function () use ($name, $adm) {
            $city = $this->qw->cityLookup($name, $adm)[0] ?? null;

            return $city ? self::mapCity($city) : null;
        });
    }

    /**
     * @return array{location_id:string, now:array, hourly:array, daily:array, warnings:array, air:?array, attribution:string, attributions:array}
     */
    public function snapshot(string $locationId): array
    {
        $ttl = config('weather.cache_ttl');
        [$lat, $lon] = $this->coordinates($locationId);

        $now = $this->now($locationId, $lat, $lon);
        $hourly = $this->cached("qw:hourly:$locationId", $ttl['hourly'], fn () => $this->qw->hourly($lat, $lon), self::mapHourly(...));
        $daily = $this->daily($locationId, $lat, $lon);
        // 预警决定严肃模式，查询失败时必须报错，不能当成“没有预警”
        $warnings = $this->warnings($locationId, $lat, $lon);

        // 空气质量失败不影响主流程
        try {
            $air = $this->cached("qw:air:$locationId", $ttl['air'], fn () => $this->qw->air($lat, $lon), self::mapAir(...));
        } catch (\Throwable) {
            $air = ['data' => null, 'attributions' => []];
        }

        return [
            'location_id' => $locationId,
            'now' => $now['data'],
            'hourly' => $hourly['data'],
            'daily' => $daily['data'],
            'warnings' => $warnings['data'],
            'air' => $air['data'],
            'attribution' => '预警信息来自当地气象部门',
            // 和风要求原样显示，内容会随数据变化（比如有预警时才有预警的来源和声明）
            'attributions' => self::mergeAttributions([$now, $hourly, $daily, $warnings, $air]),
        ];
    }

    /**
     * 全国鬼天气榜用的精简快照：只要实况、每日预报和预警（三个接口），和 snapshot 共用缓存。
     *
     * @return array{now:array, daily:array, warnings:array, attributions:array}
     */
    public function boardSnapshot(string $locationId): array
    {
        [$lat, $lon] = $this->coordinates($locationId);
        $parts = [$this->now($locationId, $lat, $lon), $this->daily($locationId, $lat, $lon), $this->warnings($locationId, $lat, $lon)];

        return [
            'now' => $parts[0]['data'],
            'daily' => $parts[1]['data'],
            'warnings' => $parts[2]['data'],
            'attributions' => self::mergeAttributions($parts),
        ];
    }

    /**
     * 只要预警（预警推送 weather:alerts 每 5 分钟查一次），和 snapshot 共用同一份 5 分钟的缓存。查询失败时抛 RuntimeException。
     *
     * @return list<array{id:string, sender:string, pub_time:?string, title:string, text:string, type_name:string, color:string, supersedes:list<string>}>
     */
    public function currentWarnings(string $locationId): array
    {
        [$lat, $lon] = $this->coordinates($locationId);

        return $this->warnings($locationId, $lat, $lon)['data'];
    }

    /**
     * 分钟级降水：未来 2 小时每 5 分钟的降水量（毫米）和一句官方描述（比如“25分钟后开始下雨”）。
     * 只有中国境内有；变天提醒和详情页的“接下来两小时”用。失败时抛 RuntimeException。
     *
     * @return array{location_id:string, summary:string, update_time:?string, items:list<array{time:string, precip:float, type:string}>, attributions:array}
     */
    public function minutely(string $locationId): array
    {
        [$lat, $lon] = $this->coordinates($locationId);
        $res = $this->cached("qw:minutely:$locationId", config('weather.cache_ttl.minutely'), fn () => $this->qw->minutely($lat, $lon), fn (array $r) => [
            'summary' => (string) ($r['summary'] ?? ''),
            'update_time' => $r['updateTime'] ?? null,
            'items' => array_map(fn (array $m) => [
                'time' => $m['fxTime'],
                'precip' => round((float) ($m['precip'] ?? 0), 2),
                'type' => ($m['type'] ?? 'rain') === 'snow' ? 'snow' : 'rain',
            ], $r['minutely'] ?? []),
        ]);

        return ['location_id' => $locationId, ...$res['data'], 'attributions' => $res['attributions']];
    }

    private function now(string $locationId, string $lat, string $lon): array
    {
        return $this->cached("qw:now:$locationId", config('weather.cache_ttl.now'), fn () => $this->qw->now($lat, $lon), self::mapNow(...));
    }

    private function daily(string $locationId, string $lat, string $lon): array
    {
        return $this->cached("qw:daily:$locationId", config('weather.cache_ttl.daily'), fn () => $this->qw->daily($lat, $lon), self::mapDaily(...));
    }

    private function warnings(string $locationId, string $lat, string $lon): array
    {
        return $this->cached("qw:warning:$locationId", config('weather.cache_ttl.warning'), fn () => $this->qw->alerts($lat, $lon), self::mapWarnings(...));
    }

    private static function mapCity(array $c): array
    {
        return [
            'location_id' => (string) $c['id'],
            'name' => $c['name'],
            'adm' => $c['adm1'] ?? null,
            'adm2' => $c['adm2'] ?? null,
            'lat' => $c['lat'] ?? null,
            'lon' => $c['lon'] ?? null,
        ];
    }

    private static function mapNow(array $n): array
    {
        return [
            'temp' => self::degrees($n['temperature'] ?? null),
            'feels_like' => self::degrees($n['feelsLike'] ?? $n['temperature'] ?? null),
            'icon' => (int) ($n['condition']['code'] ?? 100),
            'text' => $n['condition']['text'] ?? '',
            'wind_scale' => (int) ($n['wind']['scale'] ?? 0),
            'wind_dir' => config('weather.wind_dirs')[$n['wind']['direction']['compass'] ?? ''] ?? '',
            'humidity' => self::percent($n['humidity'] ?? 0),
            'obs_time' => $n['validTime'] ?? null,
        ];
    }

    private static function mapHourly(array $res): array
    {
        return array_map(fn (array $h) => [
            'time' => $h['forecastTime'],
            'temp' => self::degrees($h['temperature'] ?? null),
            'icon' => (int) $h['condition']['code'],
            'text' => $h['condition']['text'] ?? '',
            'pop' => isset($h['precipitation']['probability']) ? self::percent($h['precipitation']['probability']) : null,
            'wind_scale' => (int) ($h['wind']['scale'] ?? 0),
            'humidity' => self::percent($h['humidity'] ?? 0),
        ], $res['hours'] ?? []);
    }

    private static function mapDaily(array $res): array
    {
        return array_map(fn (array $d) => [
            'date' => substr($d['forecastStartTime'], 0, 10),
            'temp_max' => self::degrees($d['temperatureMax'] ?? null),
            'temp_min' => self::degrees($d['temperatureMin'] ?? null),
            'icon_day' => (int) $d['daytime']['condition']['code'],
            'text_day' => $d['daytime']['condition']['text'] ?? '',
            'icon_night' => (int) ($d['nighttime']['condition']['code'] ?? $d['daytime']['condition']['code']),
            'text_night' => $d['nighttime']['condition']['text'] ?? '',
            // 接口没有全天降水量，白天和夜间相加
            'precip' => round(
                ($d['daytime']['precipitation']['amount']['value'] ?? 0) + ($d['nighttime']['precipitation']['amount']['value'] ?? 0),
                2,
            ),
            'uv_index' => (int) round($d['uvIndexMax'] ?? 0),
            // 决策卡看白天，所以取白天的湿度和风力
            'humidity' => self::percent($d['daytime']['humidity'] ?? 0),
            'wind_scale' => (int) ($d['daytime']['wind']['scale'] ?? 0),
        ], $res['days'] ?? []);
    }

    private static function mapWarnings(array $res): array
    {
        // 解除消息保留原预警的颜色，还会返回 1 小时，不算生效中的预警
        $active = array_filter($res['alerts'] ?? [], fn (array $a) => ($a['messageType']['code'] ?? '') !== 'cancel');

        // 预警原文照登：标题、正文、发布单位、发布时间都不改
        return array_values(array_map(fn (array $a) => [
            'id' => $a['id'],
            'sender' => $a['senderName'] ?? '',
            'pub_time' => $a['issuedTime'] ?? null,
            'title' => $a['headline'] ?? '',
            'text' => $a['description'] ?? '',
            'type_name' => $a['eventType']['name'] ?? '',
            // 接口返回小写（yellow），解释器和 App 用首字母大写（Yellow）
            'color' => ucfirst($a['color']['code'] ?? ''),
            // 更新（update）的预警换了编号，这里是它替换掉的旧预警：预警推送靠它判断是不是同一条
            'supersedes' => array_values(array_map('strval', $a['messageType']['supersedes'] ?? [])),
        ], $active));
    }

    private static function mapAir(array $res): ?array
    {
        $indexes = $res['indexes'] ?? [];
        $index = collect($indexes)->firstWhere('code', 'cn-mee') ?? ($indexes[0] ?? null);

        return $index ? [
            'aqi' => (int) $index['aqi'],
            'category' => $index['category'] ?? '',
            'primary' => $index['primaryPollutant']['name'] ?? '',
        ] : null;
    }

    /** @param list<array{attributions:array}> $parts */
    private static function mergeAttributions(array $parts): array
    {
        return array_values(array_unique(array_merge(...array_column($parts, 'attributions'))));
    }

    /**
     * 取一段数据并缓存。归因和数据存在一起，命中缓存时才不会丢。
     * 新接口的归因在 metadata.attributions，v7 接口（分钟级降水）在 refer.sources。
     *
     * @return array{data:mixed, attributions:array}
     */
    private function cached(string $key, int $ttl, callable $fetch, callable $map): array
    {
        return Cache::remember($key, $ttl, function () use ($fetch, $map) {
            $response = $fetch();

            return [
                'data' => $map($response),
                'attributions' => $response['metadata']['attributions'] ?? $response['refer']['sources'] ?? [],
            ];
        });
    }

    /**
     * 预警和空气质量接口要用的经纬度，接口最多支持两位小数。
     *
     * @return array{string, string}
     */
    private function coordinates(string $locationId): array
    {
        return Cache::remember("qw:coord:$locationId", config('weather.cache_ttl.geo'), function () use ($locationId) {
            $city = $this->qw->cityLookup($locationId)[0] ?? null;
            if (! isset($city['lat'], $city['lon'])) {
                throw new RuntimeException("QWeather no coordinates {$locationId}");
            }

            return [number_format((float) $city['lat'], 2, '.', ''), number_format((float) $city['lon'], 2, '.', '')];
        });
    }

    /** 新接口的温度带小数，页面和规则都用整数 */
    private static function degrees(?array $temperature): int
    {
        return (int) round($temperature['value'] ?? 0);
    }

    /** 新接口的比例是 0 到 1 的小数，页面和规则都用百分比 */
    private static function percent(int|float $ratio): int
    {
        return (int) round($ratio * 100);
    }
}
