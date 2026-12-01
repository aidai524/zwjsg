<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

/** 2026-12-01：分钟级降水、定位、首页多出来的字段 */
class WeatherExtrasApiTest extends TestCase
{
    use RefreshDatabase, WeatherFixtures;

    private function minutelyResponse(array $precip): array
    {
        $items = [];
        foreach ($precip as $i => $p) {
            $items[] = ['fxTime' => sprintf('2026-11-06T10:%02d+08:00', $i * 5 % 60), 'precip' => (string) $p, 'type' => 'rain'];
        }

        return ['code' => '200', 'updateTime' => '2026-11-06T10:00+08:00', 'summary' => '15分钟后开始下雨', 'minutely' => $items,
            'refer' => ['sources' => ['https://developer.qweather.com/attribution.html'], 'license' => ['QWeather Developers License']]];
    }

    public function test_minutely_goes_by_longitude_first_and_keeps_the_sources(): void
    {
        $this->fakeQWeather();
        Http::fake(['*/v7/minutely/5m*' => Http::response($this->minutelyResponse([0, 0, 0, 0.2, 0.4]))]);

        $this->getJson('/api/v1/weather/101280101/minutely')->assertOk()
            ->assertJsonPath('data.summary', '15分钟后开始下雨')
            ->assertJsonCount(5, 'data.items')
            ->assertJsonPath('data.items.3.precip', 0.2)
            ->assertJsonPath('data.attributions.0', 'https://developer.qweather.com/attribution.html');
        Http::assertSent(fn ($r) => str_contains($r->url(), '/v7/minutely/5m') && ($r->data()['location'] ?? null) === '113.28,23.13');
        $this->getJson('/api/v1/weather/bad%20id/minutely')->assertNotFound();
    }

    public function test_minutely_failure_is_503(): void
    {
        $this->fakeQWeather();
        Http::fake(['*/v7/minutely/5m*' => Http::response(['code' => '204'])]);
        $this->getJson('/api/v1/weather/101280101/minutely')->assertStatus(503);
    }

    public function test_locate_rounds_to_a_tenth_of_a_degree_and_returns_the_district(): void
    {
        $this->fakeQWeather();

        $this->getJson('/api/v1/cities/locate?lat=23.1291&lon=113.2644')->assertOk()
            ->assertJsonPath('data.location_id', '101280101')
            ->assertJsonPath('data.name', '广州');
        Http::assertSent(fn ($r) => str_contains($r->url(), '/geo/v2/city/lookup') && ($r->data()['location'] ?? null) === '113.3,23.1');
        Http::assertNotSent(fn ($r) => str_contains(urldecode($r->url()), '113.2644'));

        $this->getJson('/api/v1/cities/locate?lat=100&lon=113')->assertStatus(422);
        $this->getJson('/api/v1/cities/locate?lat=23')->assertStatus(422);
    }

    public function test_home_page_view_has_the_new_cards_solar_term_and_dex(): void
    {
        $this->fakeQWeather();
        $view = $this->getJson('/api/v1/weather/101280101')->assertOk()->json('data.view');
        $this->assertSame(['umbrella', 'long_johns', 'car_wash', 'laundry', 'commute', 'running'], array_keys($view['decisions']));
        $this->assertArrayHasKey('solar_term', $view);
        $this->assertIsArray($view['dex']);
    }
}
