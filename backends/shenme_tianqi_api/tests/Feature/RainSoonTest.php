<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\RainSoon;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Http;
use Tests\Support\FakesPushes;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

class RainSoonTest extends TestCase
{
    use FakesPushes, RefreshDatabase, WeatherFixtures;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function items(array $precip, string $type = 'rain'): array
    {
        return array_map(fn ($p) => ['time' => '', 'precip' => (float) $p, 'type' => $type], $precip);
    }

    public function test_detect_only_when_dry_now_and_wet_within_an_hour(): void
    {
        $cfg = config('weather.rain_soon');
        $this->assertSame(['minutes' => 20, 'type' => 'rain'], RainSoon::detect($this->items([0, 0, 0, 0, 0.3]), $cfg));
        $this->assertSame(['minutes' => 10, 'type' => 'snow'], RainSoon::detect($this->items([0, 0, 0.1], 'snow'), $cfg));
        // 正在下：不提醒
        $this->assertNull(RainSoon::detect($this->items([0.2, 0.3, 0.3]), $cfg));
        $this->assertNull(RainSoon::detect($this->items([0, 0.06, 0.3]), $cfg));
        // 一小时以后才下：不提醒
        $this->assertNull(RainSoon::detect($this->items([...array_fill(0, 13, 0), 0.5]), $cfg));
        $this->assertSame(60, RainSoon::detect($this->items([...array_fill(0, 12, 0), 0.5]), $cfg)['minutes']);
        // 毛毛的不算
        $this->assertNull(RainSoon::detect($this->items([0, 0, 0.01, 0.02]), $cfg));
    }

    private function user(array $o = [], bool $phone = true): User
    {
        $user = User::factory()->create(['timezone' => 'Asia/Shanghai', 'rain_alert_on' => true, ...$o]);
        $user->cities()->create(['location_id' => '101280101', 'name' => '广州', 'adm' => '广东省', 'is_home' => true]);
        if ($phone) {
            $this->phone($user);
        }

        return $user;
    }

    public function test_command_pushes_once_with_the_official_summary_and_then_cools_down(): void
    {
        $this->fakePushes();
        $this->fakeQWeather();
        Http::fake(['*/v7/minutely/5m*' => Http::response(['code' => '200', 'summary' => '15分钟后开始下雨', 'minutely' => array_map(
            fn ($p) => ['fxTime' => '2026-11-06T10:00+08:00', 'precip' => (string) $p, 'type' => 'rain'],
            [0, 0, 0, 0.2, 0.5, 0.5],
        )])]);
        Carbon::setTestNow('2026-11-06 02:00:00'); // 北京时间 10:00

        $on = $this->user();
        $off = $this->user(['rain_alert_on' => false]);
        $noPhone = $this->user(phone: false);
        $this->artisan('weather:rain-soon')->assertSuccessful();

        $this->assertCount(1, $this->pusher->sent);
        $push = $this->pushesTo($on)[0];
        $this->assertSame('广州大约 15 分钟后下雨', $push->title);
        $this->assertSame('15分钟后开始下雨', $push->body);
        $this->assertSame(['type' => 'rain_soon', 'location_id' => '101280101'], $push->data);
        $this->assertSame('rain', $push->channel);
        $this->assertSame('rain-soon', $push->collapseKey);
        $this->assertSame([], $this->pushesTo($off));
        $this->assertSame([], $this->pushesTo($noPhone));

        // 3 小时内不再推
        Carbon::setTestNow('2026-11-06 03:00:00');
        $this->artisan('weather:rain-soon')->assertSuccessful();
        $this->assertCount(1, $this->pusher->sent);

        // 夜里不推
        Carbon::setTestNow('2026-11-06 15:00:00'); // 北京时间 23:00
        $this->artisan('weather:rain-soon')->assertSuccessful();
        $this->assertCount(1, $this->pusher->sent);
    }
}
