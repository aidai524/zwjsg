<?php

namespace Tests\Support;

use App\Models\User;
use App\Services\PushService;
use Series\Push\PushMessage;

/** 测试里的推送：换成 [FakePusher]，按人查推了什么（设备号带着人的 id） */
trait FakesPushes
{
    protected FakePusher $pusher;

    protected function fakePushes(): FakePusher
    {
        $this->pusher = new FakePusher;
        $this->app->instance(PushService::class, new PushService(fn () => $this->pusher));

        return $this->pusher;
    }

    /** 给这个人登记一台能收推送的手机，返回设备号 */
    protected function phone(User $user, string $platform = 'ios'): string
    {
        $token = "u{$user->id}-{$platform}-".count($user->pushDevices()->get());
        $user->pushDevices()->create(['platform' => $platform, 'token' => $token]);

        return $token;
    }

    /** @return list<PushMessage> 推到这个人手机上的推送（每台手机一条） */
    protected function pushesTo(User $user): array
    {
        $mine = array_filter($this->pusher->sent, fn (array $s) => str_starts_with($s[0], "u{$user->id}-"));

        return array_values(array_map(fn (array $s) => $s[1], $mine));
    }
}
