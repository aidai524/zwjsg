<?php

namespace App\Services;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Support\Facades\Http;
use RuntimeException;

/**
 * 和风天气接口的薄封装。只做请求和错误处理，不做业务判断。
 * 文档：https://dev.qweather.com/docs/api/
 */
class QWeatherClient
{
    /**
     * 城市搜索。$keyword 可以是名字、LocationID，也可以是“经度,纬度”（坐标反查，定位用）；
     * $adm 限定在某个省份里找（重名的城市）
     */
    public function cityLookup(string $keyword, ?string $adm = null): array
    {
        $query = ['location' => $keyword, 'number' => 10, 'range' => 'cn'] + ($adm ? ['adm' => $adm] : []);

        return $this->get('/geo/v2/city/lookup', $query)['location'] ?? [];
    }

    /** 分钟级降水（只有中国境内）：未来 2 小时每 5 分钟。这个接口还是 v7 的路径，参数是“经度,纬度” */
    public function minutely(string $lat, string $lon): array
    {
        return $this->get('/v7/minutely/5m', ['location' => "{$lon},{$lat}"]);
    }

    // 下面都按经纬度查询，最多两位小数。localTime 让时间带本地时区，默认是 UTC

    public function now(string $lat, string $lon): array
    {
        return $this->get("/weather/v1/current/{$lat}/{$lon}", ['localTime' => 'true']);
    }

    public function hourly(string $lat, string $lon): array
    {
        return $this->get("/weather/v1/hourly/{$lat}/{$lon}", ['hours' => 24, 'localTime' => 'true']);
    }

    public function daily(string $lat, string $lon): array
    {
        return $this->get("/weather/v1/daily/{$lat}/{$lon}", ['days' => 7, 'localTime' => 'true']);
    }

    public function alerts(string $lat, string $lon): array
    {
        return $this->get("/weatheralert/v1/current/{$lat}/{$lon}", ['localTime' => 'true']);
    }

    public function air(string $lat, string $lon): array
    {
        return $this->get("/airquality/v1/current/{$lat}/{$lon}", []);
    }

    private function get(string $path, array $query): array
    {
        try {
            $res = $this->http()->get($path, $query + ['lang' => 'zh']);
        } catch (ConnectionException $e) {
            // 超时、断网、没配 Host 都走这里；ConnectionException 不是 RuntimeException，不转换调用方接不住
            throw new RuntimeException("QWeather unreachable {$path}", previous: $e);
        }

        if (! $res->successful()) {
            throw new RuntimeException("QWeather HTTP {$res->status()} {$path}");
        }

        $body = $res->json() ?? [];
        // v7 / geo 接口用 code 字段表示业务状态，200 才是成功
        if (isset($body['code']) && (string) $body['code'] !== '200') {
            throw new RuntimeException("QWeather code {$body['code']} {$path}");
        }

        return $body;
    }

    private function http(): PendingRequest
    {
        $host = config('services.qweather.host');

        return Http::baseUrl(str_starts_with($host, 'http') ? $host : "https://{$host}")
            ->withHeaders(['X-QW-Api-Key' => (string) config('services.qweather.key')])
            ->acceptJson()
            ->timeout(config('services.qweather.timeout', 5))
            ->retry(1, 200, throw: false);
    }
}
