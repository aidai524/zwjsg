<?php

namespace Tests\Feature;

use App\Models\BoardDay;
use App\Services\GhostScore;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Http;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

class BoardTest extends TestCase
{
    use RefreshDatabase, WeatherFixtures;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    public function test_score_adds_up_official_numbers_and_names_warnings_as_issued(): void
    {
        $snap = [
            'now' => ['icon' => 101],
            'daily' => [$this->day('2026-11-06', ['temp_max' => 30, 'temp_min' => 14, 'precip' => 30.0, 'icon_day' => 310])],
            'warnings' => [['color' => 'Orange', 'type_name' => '暴雨']],
        ];
        [$score, $reasons] = GhostScore::score($snap, 22);
        // 温差 16 → (16-10+2)*2=16；比昨天升 8 → (8-6+2)*3=12；降水 30 → 15；暴雨 15；橙色预警 20
        $this->assertSame(16 + 12 + 15 + 15 + 20, $score);
        $this->assertSame(['暴雨橙色预警', '一天温差 16°', '降水 30 毫米'], $reasons);

        [$calm] = GhostScore::score(['now' => ['icon' => 101], 'daily' => [$this->day('2026-11-06')], 'warnings' => []]);
        $this->assertSame(4, $calm); // 默认温差 10°
    }

    public function test_command_ranks_cities_and_endpoint_reads_today_or_falls_back_to_yesterday(): void
    {
        config(['weather.board.cities' => [['广州', '广东省'], ['北京', '北京市']]]);
        // 两个城市各给一个 LocationID；北京温差大一点（先注册的假接口先匹配，所以放在 fakeQWeather 前面）
        Http::fake([
            '*/geo/v2/city/lookup*' => function (Request $r) {
                $beijing = in_array($r->data()['location'] ?? '', ['北京', '101010100'], true);

                return Http::response(['code' => '200', 'location' => [$beijing
                    ? ['id' => '101010100', 'name' => '北京', 'adm1' => '北京市', 'adm2' => '北京', 'lat' => '39.90', 'lon' => '116.40']
                    : ['id' => '101280101', 'name' => '广州', 'adm1' => '广东省', 'adm2' => '广州', 'lat' => '23.12', 'lon' => '113.28']]]);
            },
            '*/weather/v1/daily/39.90/*' => Http::response(['days' => [$this->forecastDay('2026-11-06', ['temperatureMax' => ['value' => 20], 'temperatureMin' => ['value' => 2]])]]),
        ]);
        $this->fakeQWeather();
        Carbon::setTestNow('2026-11-06 00:00:00'); // 北京时间 08:00

        $this->getJson('/api/v1/board')->assertOk()->assertJsonPath('data.items', [])->assertJsonPath('data.date', null);

        $this->artisan('weather:board')->assertSuccessful();
        $this->assertSame(2, BoardDay::count());

        $res = $this->getJson('/api/v1/board')->assertOk()
            ->assertJsonPath('data.date', '2026-11-06')
            ->assertJsonPath('data.stale', false)
            ->assertJsonPath('data.items.0.name', '北京')
            ->assertJsonPath('data.items.0.rank', 1)
            ->assertJsonPath('data.items.0.reasons.0', '一天温差 18°')
            ->assertJsonPath('data.items.1.name', '广州');
        $this->assertNotEmpty($res->json('data.attributions'));

        Carbon::setTestNow('2026-11-07 00:00:00');
        $this->getJson('/api/v1/board')->assertOk()->assertJsonPath('data.stale', true)->assertJsonPath('data.date', '2026-11-06');
    }
}
