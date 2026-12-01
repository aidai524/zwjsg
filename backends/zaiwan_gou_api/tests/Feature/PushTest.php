<?php

namespace Tests\Feature;

use App\Models\DogGroup;
use App\Models\PushDevice;
use App\Models\User;
use App\Services\PushService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Laravel\Sanctum\Sanctum;
use Series\Push\ApnsPusher;
use Series\Push\EmasPusher;
use Series\Push\PushMessage;
use Series\Push\Pusher;
use Series\Push\PushResult;
use Tests\TestCase;

/** 记下发了哪些推送的假驱动；[$invalid] 里的设备号回“作废了” */
class FakePusher implements Pusher
{
    /** @var list<array{0: string, 1: PushMessage}> */
    public array $sent = [];

    public function __construct(public array $invalid = []) {}

    public function send(string $token, PushMessage $message): PushResult
    {
        if (in_array($token, $this->invalid, true)) {
            return PushResult::InvalidToken;
        }
        $this->sent[] = [$token, $message];

        return PushResult::Sent;
    }
}

class PushTest extends TestCase
{
    use RefreshDatabase;

    private FakePusher $fake;

    protected function setUp(): void
    {
        parent::setUp();
        $this->fake = new FakePusher;
        $this->app->instance(PushService::class, new PushService(fn () => $this->fake));
    }

    private function group(User ...$members): DogGroup
    {
        $group = DogGroup::create(['name' => '宿舍狗窝', 'invite_code' => DogGroup::newInviteCode(), 'owner_id' => $members[0]->id]);
        foreach ($members as $m) {
            $group->members()->attach($m->id);
        }

        return $group;
    }

    public function test_register_device_moves_between_accounts_and_can_be_removed(): void
    {
        [$a, $b] = User::factory()->count(2)->create();
        Sanctum::actingAs($a);
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1', 'app_version' => '0.1.0'])->assertOk();
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1'])->assertOk();
        $this->assertSame(1, PushDevice::count());

        // 同一台手机换个账号登录：设备归新账号
        Sanctum::actingAs($b);
        $this->putJson('/api/v1/me/push-device', ['platform' => 'ios', 'token' => 'tok-1'])->assertOk();
        $this->assertSame($b->id, PushDevice::first()->user_id);

        $this->putJson('/api/v1/me/push-device', ['platform' => 'windows', 'token' => 'x'])->assertStatus(422);
        $this->deleteJson('/api/v1/me/push-device', ['token' => 'tok-1'])->assertOk();
        $this->assertSame(0, PushDevice::count());
    }

    public function test_nudge_pushes_to_every_device_of_the_recipient_without_dog_degree(): void
    {
        $sender = User::factory()->create(['nickname' => '阿强']);
        $recipient = User::factory()->create(['nickname' => '小王']);
        $group = $this->group($sender, $recipient);
        $recipient->pushDevices()->create(['platform' => 'ios', 'token' => 'phone']);
        $recipient->pushDevices()->create(['platform' => 'android', 'token' => 'pad']);

        Sanctum::actingAs($sender);
        $this->postJson("/api/v1/groups/{$group->id}/nudges", ['recipient_id' => $recipient->id])->assertCreated();

        $this->assertCount(2, $this->fake->sent);
        [$token, $message] = $this->fake->sent[0];
        $this->assertSame('phone', $token);
        $this->assertSame('汪！阿强叫你放下手机', $message->title);
        $this->assertStringContainsString('宿舍狗窝', $message->body);
        $this->assertSame(['type' => 'nudge', 'group_id' => $group->id], $message->data);
        $this->assertSame('nudge', $message->channel);
    }

    public function test_muted_recipient_gets_no_push_and_dead_tokens_are_dropped(): void
    {
        $sender = User::factory()->create();
        $quiet = User::factory()->create();
        $loud = User::factory()->create();
        $group = $this->group($sender, $quiet, $loud);
        $group->members()->updateExistingPivot($quiet->id, ['mute_nudges' => true]);
        $quiet->pushDevices()->create(['platform' => 'ios', 'token' => 'quiet']);
        $loud->pushDevices()->create(['platform' => 'ios', 'token' => 'dead']);
        $loud->pushDevices()->create(['platform' => 'ios', 'token' => 'alive']);
        $this->fake->invalid = ['dead'];

        Sanctum::actingAs($sender);
        $this->postJson("/api/v1/groups/{$group->id}/nudges", ['recipient_id' => $quiet->id])->assertCreated();
        $this->assertSame([], $this->fake->sent);

        $this->postJson("/api/v1/groups/{$group->id}/nudges", ['recipient_id' => $loud->id])->assertCreated();
        $this->assertSame(['alive'], array_column($this->fake->sent, 0));
        $this->assertSame(['alive'], $loud->pushDevices()->pluck('token')->all());
    }

    public function test_apns_request_and_jwt(): void
    {
        $key = openssl_pkey_new(['curve_name' => 'prime256v1', 'private_key_type' => OPENSSL_KEYTYPE_EC]);
        openssl_pkey_export($key, $pem);
        $path = tempnam(sys_get_temp_dir(), 'apns');
        file_put_contents($path, $pem);

        $jwt = ApnsPusher::makeJwt('KEY123', 'TEAM42', $pem, 1_700_000_000);
        [$head, $claims, $sig] = explode('.', $jwt);
        $decode = fn (string $p) => base64_decode(strtr($p, '-_', '+/'));
        $this->assertSame(['alg' => 'ES256', 'kid' => 'KEY123'], json_decode($decode($head), true));
        $this->assertSame(['iss' => 'TEAM42', 'iat' => 1_700_000_000], json_decode($decode($claims), true));
        $this->assertSame(64, strlen($decode($sig)));
        // R||S 换回 DER 能用公钥验过
        $raw = $decode($sig);
        $int = function (string $b): string {
            $b = ltrim($b, "\x00");
            if ($b === '') {
                return "\x00";
            }

            return ord($b[0]) & 0x80 ? "\x00".$b : $b;
        };
        $r = $int(substr($raw, 0, 32));
        $s = $int(substr($raw, 32));
        $der = "\x30".chr(4 + strlen($r) + strlen($s))."\x02".chr(strlen($r)).$r."\x02".chr(strlen($s)).$s;
        $public = openssl_pkey_get_details($key)['key'];
        $this->assertSame(1, openssl_verify("{$head}.{$claims}", $der, $public, OPENSSL_ALGO_SHA256));

        Http::fake([
            'api.sandbox.push.apple.com/3/device/good' => Http::response('', 200),
            'api.sandbox.push.apple.com/3/device/gone' => Http::response(['reason' => 'Unregistered'], 410),
        ]);
        $pusher = new ApnsPusher('KEY123', 'TEAM42', 'com.zwjsg.zwjsgApp', $path, sandbox: true);
        $message = new PushMessage('汪！', '来自「狗窝」', ['type' => 'nudge'], 'nudge', 'nudge-1');
        $this->assertSame(PushResult::Sent, $pusher->send('good', $message));
        $this->assertSame(PushResult::InvalidToken, $pusher->send('gone', $message));
        Http::assertSent(function ($request) {
            return $request->url() === 'https://api.sandbox.push.apple.com/3/device/good'
                && $request->header('apns-topic')[0] === 'com.zwjsg.zwjsgApp'
                && $request->header('apns-push-type')[0] === 'alert'
                && $request->header('apns-collapse-id')[0] === 'nudge-1'
                && str_starts_with($request->header('authorization')[0], 'bearer ')
                && $request['aps']['alert']['title'] === '汪！'
                && $request['type'] === 'nudge';
        });

        // 没配好不发，也不报错
        $this->assertSame(PushResult::Failed, (new ApnsPusher(null, null, null, null))->send('good', $message));
        unlink($path);
    }

    public function test_emas_request_is_signed_and_targets_one_device(): void
    {
        Http::fake(['cloudpush.aliyuncs.com/*' => Http::response(['RequestId' => 'r1', 'MessageId' => 'm1'])]);
        $pusher = new EmasPusher('AK', 'SECRET', '333222111');
        $message = new PushMessage('汪！阿强叫你放下手机', '来自「狗窝」', ['type' => 'nudge', 'group_id' => 3], 'nudge');
        $this->assertSame(PushResult::Sent, $pusher->send('device-abc', $message));

        Http::assertSent(function ($request) {
            parse_str(parse_url($request->url(), PHP_URL_QUERY), $q);

            return $request->method() === 'POST'
                && $request->header('x-acs-action')[0] === 'Push'
                && $request->header('x-acs-version')[0] === '2016-08-01'
                && str_starts_with($request->header('Authorization')[0], 'ACS3-HMAC-SHA256 Credential=AK,')
                && $q['AppKey'] === '333222111' && $q['Target'] === 'DEVICE' && $q['TargetValue'] === 'device-abc'
                && $q['DeviceType'] === 'ANDROID' && $q['PushType'] === 'NOTICE'
                && $q['AndroidNotificationChannel'] === 'nudge'
                && json_decode($q['AndroidExtParameters'], true) === ['type' => 'nudge', 'group_id' => 3];
        });

        Http::fake(['cloudpush.example.test/*' => Http::response(['Code' => 'InvalidParameter', 'Message' => 'x'], 400)]);
        $failing = new EmasPusher('AK', 'SECRET', '333222111', endpoint: 'cloudpush.example.test');
        $this->assertSame(PushResult::Failed, $failing->send('device-abc', $message));
        $this->assertSame(PushResult::Failed, (new EmasPusher(null, null, null))->send('device-abc', $message));
    }

    public function test_logout_and_account_deletion_clean_up_devices(): void
    {
        $user = User::factory()->create();
        $user->pushDevices()->create(['platform' => 'android', 'token' => 'd1']);
        Sanctum::actingAs($user);
        $this->deleteJson('/api/v1/me')->assertOk();
        $this->assertSame(0, PushDevice::count());
    }
}
