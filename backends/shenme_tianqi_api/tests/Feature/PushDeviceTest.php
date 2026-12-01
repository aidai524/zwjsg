<?php

namespace Tests\Feature;

use App\Models\AlertPush;
use App\Models\PushDevice;
use App\Models\User;
use App\Services\PushService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Http;
use Laravel\Sanctum\Sanctum;
use Series\Push\EmasPusher;
use Series\Push\PushMessage;
use Tests\Support\FakesPushes;
use Tests\Support\WeatherFixtures;
use Tests\TestCase;

/** 推送设备号的登记和删除，最近打开 App 的日期，共用包的阿里云推送参数 */
class PushDeviceTest extends TestCase
{
    use FakesPushes, RefreshDatabase, WeatherFixtures;

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    public function test_register_device_moves_between_accounts_and_can_be_removed(): void
    {
        [$a, $b] = User::factory()->count(2)->create();
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1'])->assertUnauthorized();

        Sanctum::actingAs($a);
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1', 'app_version' => '0.1.0'])->assertOk();
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1'])->assertOk();
        $this->assertSame(1, PushDevice::count());

        // 同一台手机换个账号登录：设备归新账号
        Sanctum::actingAs($b);
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1'])->assertOk();
        $this->assertSame($b->id, PushDevice::first()->user_id);

        $this->putJson('/api/v1/me/push-device', ['platform' => 'windows', 'token' => 'x'])->assertStatus(422);
        // 别人的设备号删不掉
        Sanctum::actingAs($a);
        $this->deleteJson('/api/v1/me/push-device', ['token' => 'tok-1'])->assertOk();
        $this->assertSame(1, PushDevice::count());

        Sanctum::actingAs($b);
        $this->deleteJson('/api/v1/me/push-device', ['token' => 'tok-1'])->assertOk();
        $this->assertSame(0, PushDevice::count());
    }

    public function test_registering_again_refreshes_the_last_seen_time(): void
    {
        $user = User::factory()->create();
        Carbon::setTestNow('2026-11-01 00:00:00');
        Sanctum::actingAs($user);
        $this->putJson('/api/v1/me/push-device', ['platform' => 'android', 'token' => 'dev-1'])->assertOk();

        Carbon::setTestNow('2026-11-20 00:00:00');
        $this->putJson('/api/v1/me/push-device', ['platform' => 'android', 'token' => 'dev-1'])->assertOk();
        $this->assertSame('2026-11-20 00:00:00', PushDevice::first()->updated_at->format('Y-m-d H:i:s'));
    }

    public function test_dead_ios_tokens_are_dropped_and_other_devices_still_get_it(): void
    {
        $fake = $this->fakePushes();
        $user = User::factory()->create();
        $dead = $this->phone($user);
        $alive = $this->phone($user, 'android');
        $fake->invalid = [$dead];

        $sent = app(PushService::class)->toUser($user, new PushMessage('标题', '正文'));

        $this->assertSame(1, $sent);
        $this->assertSame([$alive], $user->pushDevices()->pluck('token')->all());
    }

    public function test_account_deletion_removes_devices_and_alert_records(): void
    {
        $user = User::factory()->create();
        $user->pushDevices()->create(['platform' => 'android', 'token' => 'd1']);
        AlertPush::create(['user_id' => $user->id, 'location_id' => '101280101', 'warning_id' => 'w1', 'color' => 'Yellow']);

        Sanctum::actingAs($user);
        $this->deleteJson('/api/v1/me')->assertOk();

        // 记“今天打开过”的中间件不能把刚注销的账号又存回去
        $this->assertSame(0, User::count());
        $this->assertSame(0, PushDevice::count());
        $this->assertSame(0, AlertPush::count());
    }

    public function test_settings_no_longer_take_a_push_token(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);
        $this->patchJson('/api/v1/me/settings', ['push_token' => 'abc', 'alert_push_on' => false])->assertOk()
            ->assertJsonPath('data.alert_push_on', false);
        $this->assertSame(0, PushDevice::count());
    }

    public function test_using_the_app_records_only_todays_local_date(): void
    {
        // UTC 16:30 = 北京时间第二天 00:30
        Carbon::setTestNow('2026-11-06 16:30:00');
        $user = User::factory()->create(['timezone' => 'Asia/Shanghai']);
        $updatedAt = $user->updated_at->toIso8601String();

        $this->actingAs($user, 'sanctum')->getJson('/api/v1/me')->assertOk();

        $fresh = $user->fresh();
        $this->assertSame('2026-11-07', $fresh->last_opened_on);
        $this->assertSame($updatedAt, $fresh->updated_at->toIso8601String());
    }

    public function test_checking_the_weather_counts_but_the_widget_does_not(): void
    {
        Carbon::setTestNow('2026-11-06 02:00:00');
        $this->fakeQWeather();
        $user = User::factory()->create();
        $token = $user->createToken('app')->plainTextToken;

        $this->getJson('/api/v1/widget/101280101', ['Authorization' => "Bearer {$token}"])->assertOk();
        $this->assertNull($user->fresh()->last_opened_on);

        $this->getJson('/api/v1/weather/101280101')->assertOk();
        $this->assertNull($user->fresh()->last_opened_on);

        $this->getJson('/api/v1/weather/101280101', ['Authorization' => "Bearer {$token}"])->assertOk();
        $this->assertSame('2026-11-06', $user->fresh()->last_opened_on);
    }

    public function test_emas_turns_the_collapse_key_into_a_stable_notify_id(): void
    {
        $now = 1_800_000_000;
        $with = EmasPusher::query('333', 'dev', new PushMessage('t', 'b', ['type' => 'alert'], 'alert', 'alert-w1'), $now);
        $again = EmasPusher::query('333', 'dev', new PushMessage('t2', 'b2', [], 'alert', 'alert-w1'), $now);
        $without = EmasPusher::query('333', 'dev', new PushMessage('t', 'b', [], 'alert'), $now);

        $this->assertSame((string) EmasPusher::notifyId('alert-w1'), $with['AndroidNotificationNotifyId']);
        $this->assertSame($with['AndroidNotificationNotifyId'], $again['AndroidNotificationNotifyId']);
        $this->assertGreaterThan(0, (int) $with['AndroidNotificationNotifyId']);
        $this->assertArrayNotHasKey('AndroidNotificationNotifyId', $without);
        $this->assertSame('alert', $with['AndroidNotificationChannel']);

        // 签名、发请求和狗后端一样（共用包）：这里只看请求带上了 NotifyId
        Http::fake(['cloudpush.aliyuncs.com/*' => Http::response(['RequestId' => 'r1', 'MessageId' => 'm1'])]);
        (new EmasPusher('AK', 'SECRET', '333'))->send('dev', new PushMessage('t', 'b', [], 'care', 'care-9'));
        Http::assertSent(function ($request) {
            parse_str(parse_url($request->url(), PHP_URL_QUERY), $q);

            return $q['AndroidNotificationNotifyId'] === (string) EmasPusher::notifyId('care-9') && $q['AndroidNotificationChannel'] === 'care';
        });
    }
}
