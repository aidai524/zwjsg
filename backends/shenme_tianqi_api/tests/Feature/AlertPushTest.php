<?php

namespace Tests\Feature;

use App\Models\AlertPush;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Tests\Support\FakesPushes;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

class AlertPushTest extends TestCase
{
    use FakesPushes, RefreshDatabase, WeatherFixtures;

    /** 和风预警接口这次返回的预警；改了以后要清缓存（预警缓存 5 分钟） */
    private array $alerts = [];

    private bool $qweatherDown = false;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fakePushes();
        Carbon::setTestNow('2026-11-06 00:00:00');
        Http::fake([
            '*/geo/v2/city/lookup*' => Http::response(['code' => '200', 'location' => [
                ['id' => '101280101', 'name' => '广州', 'adm1' => '广东省', 'adm2' => '广州', 'lat' => '23.12518', 'lon' => '113.28064'],
            ]]),
            '*/weatheralert/v1/current/*' => fn () => $this->qweatherDown
                ? Http::response('', 500)
                : Http::response(['metadata' => ['zeroResult' => $this->alerts === []], 'alerts' => $this->alerts]),
        ]);
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    private function resident(array $attrs = [], bool $phone = true, string $locationId = '101280101'): User
    {
        $user = User::factory()->create($attrs + ['alert_push_on' => true]);
        $user->cities()->create(['location_id' => $locationId, 'name' => '广州', 'adm' => '广东省', 'is_home' => true]);
        if ($phone) {
            $this->phone($user);
        }

        return $user;
    }

    private function check(array $alerts): void
    {
        $this->alerts = $alerts;
        Cache::flush();
        $this->artisan('weather:alerts')->assertSuccessful();
    }

    private function yellow(array $o = []): array
    {
        return $this->alert($o + [
            'id' => 'w-yellow',
            'color' => ['code' => 'yellow', 'red' => 255, 'green' => 255, 'blue' => 0, 'alpha' => 1],
            'headline' => '广州市气象台发布暴雨黄色预警信号',
        ]);
    }

    public function test_new_yellow_warning_is_pushed_once_with_the_original_title(): void
    {
        $user = $this->resident();

        $this->check([$this->yellow()]);
        $this->check([$this->yellow()]);

        $pushes = $this->pushesTo($user);
        $this->assertCount(1, $pushes);
        $this->assertSame('广州市气象台发布暴雨黄色预警信号', $pushes[0]->title);
        $this->assertSame('广州市气象台 11月6日 07:00 发布，点开看原文和防御指南', $pushes[0]->body);
        $this->assertSame(['type' => 'alert', 'location_id' => '101280101'], $pushes[0]->data);
        $this->assertSame('alert', $pushes[0]->channel);
        $this->assertSame('alert-w-yellow', $pushes[0]->collapseKey);
    }

    public function test_blue_warnings_and_cancelled_warnings_are_not_pushed(): void
    {
        $user = $this->resident();

        $this->check([
            $this->alert(['id' => 'w-blue', 'color' => ['code' => 'blue', 'red' => 0, 'green' => 0, 'blue' => 255, 'alpha' => 1]]),
            $this->alert(['id' => 'w-cancel', 'messageType' => ['code' => 'cancel', 'supersedes' => []]]),
        ]);

        $this->assertSame([], $this->pushesTo($user));
        $this->assertSame(0, AlertPush::count());
    }

    public function test_only_people_with_alerts_on_and_a_phone_get_it(): void
    {
        $on = $this->resident();
        $off = $this->resident(['alert_push_on' => false]);
        $noPhone = $this->resident(phone: false);
        $elsewhere = $this->resident(locationId: '101010100');

        // 北京的人也会查一次北京（假接口两个城市给的是同一条预警），这里只看广州的三个人
        $this->check([$this->yellow()]);

        $this->assertCount(1, $this->pushesTo($on));
        $this->assertSame([], $this->pushesTo($off));
        $this->assertSame([], $this->pushesTo($noPhone));
        $this->assertEqualsCanonicalizing(['101280101', '101010100'], AlertPush::pluck('location_id')->all());
        $this->assertCount(1, $this->pushesTo($elsewhere));
    }

    public function test_update_with_the_same_color_is_not_pushed_again_but_an_upgrade_is(): void
    {
        $user = $this->resident();
        $this->check([$this->yellow()]);

        // 气象台更新了黄色预警（延长时间）：换了编号，替换掉原来那条，颜色没变 → 不推
        $this->check([$this->yellow(['id' => 'w-yellow-2', 'messageType' => ['code' => 'update', 'supersedes' => ['w-yellow']]])]);
        $this->assertCount(1, $this->pushesTo($user));

        // 升级成橙色 → 推
        $this->check([$this->alert(['id' => 'w-orange', 'messageType' => ['code' => 'update', 'supersedes' => ['w-yellow-2']]])]);
        $pushes = $this->pushesTo($user);
        $this->assertCount(2, $pushes);
        $this->assertSame('广州市气象台发布暴雨橙色预警信号', $pushes[1]->title);

        // 又降回黄色 → 不推
        $this->check([$this->yellow(['id' => 'w-yellow-3', 'messageType' => ['code' => 'update', 'supersedes' => ['w-orange']]])]);
        $this->assertCount(2, $this->pushesTo($user));
    }

    public function test_someone_who_turns_alerts_on_later_still_gets_the_active_warning(): void
    {
        $user = $this->resident(['alert_push_on' => false]);
        $this->check([$this->yellow()]);
        $this->assertSame([], $this->pushesTo($user));

        $user->update(['alert_push_on' => true]);
        $this->check([$this->yellow()]);
        $this->assertCount(1, $this->pushesTo($user));
    }

    public function test_qweather_down_means_no_push_and_no_record(): void
    {
        $user = $this->resident();
        $this->qweatherDown = true;

        $this->check([$this->yellow()]);

        $this->assertSame([], $this->pushesTo($user));
        $this->assertSame(0, AlertPush::count());
    }

    public function test_push_records_are_pruned_after_30_days(): void
    {
        $this->resident();
        $this->check([$this->yellow()]);
        $this->assertSame(1, AlertPush::count());

        Carbon::setTestNow(now()->addDays(31));
        $this->artisan('alerts:prune')->assertSuccessful();
        $this->assertSame(0, AlertPush::count());
    }
}
