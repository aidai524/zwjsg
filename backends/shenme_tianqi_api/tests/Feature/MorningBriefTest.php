<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Tests\Support\FakesPushes;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

class MorningBriefTest extends TestCase
{
    use FakesPushes, RefreshDatabase, WeatherFixtures;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePushes();
        Carbon::setTestNow('2026-11-05 23:30:00'); // UTC，北京时间 11 月 6 日周五 07:30
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    /** 常驻广州、工作日 07:30 推、有一台手机的人 */
    private function cantonese(array $attrs = [], bool $phone = true): User
    {
        $user = User::factory()->create($attrs + [
            'timezone' => 'Asia/Shanghai', 'morning_push_on' => true, 'morning_push_weekday' => '07:30',
        ]);
        $user->cities()->create(['location_id' => '101280101', 'name' => '广州', 'adm' => '广东省', 'is_home' => true]);
        if ($phone) {
            $this->phone($user);
        }

        return $user;
    }

    public function test_title_writes_the_temperature_in_each_users_unit(): void
    {
        $this->fakeQWeather();
        $c = $this->cantonese(['temp_unit' => 'c']);
        $f = $this->cantonese(['temp_unit' => 'f']);

        $this->artisan('weather:morning')->assertSuccessful();

        $this->assertStringStartsWith('广州 20° · 伞：', $this->pushesTo($c)[0]->title);
        $this->assertStringStartsWith('广州 68° · 伞：', $this->pushesTo($f)[0]->title);
        $push = $this->pushesTo($c)[0];
        $this->assertSame(['type' => 'morning', 'location_id' => '101280101'], $push->data);
        $this->assertSame('morning', $push->channel);
        $this->assertNotSame('', $push->body);
    }

    public function test_serious_mode_pushes_the_warning_title_with_sender_and_time_and_no_quip(): void
    {
        $this->fakeQWeather(warnings: [$this->alert()]);
        $user = $this->cantonese();

        $this->artisan('weather:morning')->assertSuccessful();

        $push = $this->pushesTo($user)[0];
        $this->assertSame('广州市气象台发布暴雨橙色预警信号', $push->title);
        $this->assertSame('广州市气象台 11月6日 07:00 发布，点开看原文', $push->body);
        $this->assertSame(['type' => 'morning', 'location_id' => '101280101'], $push->data);
    }

    public function test_only_once_a_day_and_only_at_the_users_time(): void
    {
        $this->fakeQWeather();
        $user = $this->cantonese();
        $late = $this->cantonese(['morning_push_weekday' => '08:00']);

        $this->artisan('weather:morning')->assertSuccessful();
        $this->artisan('weather:morning')->assertSuccessful();
        $this->assertCount(1, $this->pushesTo($user));
        $this->assertSame([], $this->pushesTo($late));
        $this->assertSame('2026-11-06', $user->fresh()->morning_sent_on);

        // 推过以后把时间改到 08:00，今天也不会再推一遍
        $user->update(['morning_push_weekday' => '08:00']);
        Carbon::setTestNow('2026-11-06 00:00:00');
        $this->artisan('weather:morning')->assertSuccessful();
        $this->assertCount(1, $this->pushesTo($user));
        $this->assertCount(1, $this->pushesTo($late));
    }

    public function test_people_without_a_phone_or_with_the_brief_off_are_skipped(): void
    {
        $this->fakeQWeather();
        $noPhone = $this->cantonese(phone: false);
        $off = $this->cantonese(['morning_push_on' => false]);

        $this->artisan('weather:morning')->assertSuccessful();

        $this->assertSame([], $this->pusher->sent);
        $this->assertNull($noPhone->fresh()->morning_sent_on);
        $this->assertNull($off->fresh()->morning_sent_on);
    }

    public function test_seven_days_without_opening_the_app_drops_to_once_a_week(): void
    {
        $this->fakeQWeather();
        // 10 月 30 日最后一次打开，到 11 月 6 日正好 7 天没打开；昨天还推过一次
        $user = $this->cantonese();
        $user->forceFill(['last_opened_on' => '2026-10-30', 'morning_sent_on' => '2026-11-05'])->save();

        $this->artisan('weather:morning')->assertSuccessful();
        $this->assertSame([], $this->pushesTo($user));

        // 距上次推满 7 天（11 月 12 日周四）才推
        foreach (['2026-11-06', '2026-11-07', '2026-11-08', '2026-11-09', '2026-11-10', '2026-11-11'] as $day) {
            Carbon::setTestNow(Carbon::parse("{$day} 07:30", 'Asia/Shanghai')->utc());
            $this->artisan('weather:morning')->assertSuccessful();
        }
        $this->assertSame([], $this->pushesTo($user));

        Carbon::setTestNow(Carbon::parse('2026-11-12 07:30', 'Asia/Shanghai')->utc());
        $this->artisan('weather:morning')->assertSuccessful();
        $this->assertCount(1, $this->pushesTo($user));

        // 第二天又不推了
        Carbon::setTestNow(Carbon::parse('2026-11-13 07:30', 'Asia/Shanghai')->utc());
        $this->artisan('weather:morning')->assertSuccessful();
        $this->assertCount(1, $this->pushesTo($user));
    }

    public function test_opening_the_app_brings_the_daily_brief_back(): void
    {
        $this->fakeQWeather();
        $user = $this->cantonese();
        $user->forceFill(['last_opened_on' => '2026-10-20', 'morning_sent_on' => '2026-11-05'])->save();

        // 11 月 6 日白天打开了 App（查了一次天气）
        Carbon::setTestNow(Carbon::parse('2026-11-06 12:00', 'Asia/Shanghai')->utc());
        $this->actingAs($user, 'sanctum')->getJson('/api/v1/weather/101280101')->assertOk();
        $this->assertSame('2026-11-06', $user->fresh()->last_opened_on);

        // 第二天（周六 09:00）照常推
        Carbon::setTestNow(Carbon::parse('2026-11-07 09:00', 'Asia/Shanghai')->utc());
        $this->artisan('weather:morning')->assertSuccessful();
        $this->assertCount(1, $this->pushesTo($user));
    }
}
