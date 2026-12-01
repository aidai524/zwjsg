<?php

namespace Tests\Support;

use Series\Push\Pusher;
use Series\Push\PushMessage;
use Series\Push\PushResult;

/** 记下发了哪些推送的假驱动；[$invalid] 里的设备号回“作废了”（像苹果说卸载了） */
class FakePusher implements Pusher
{
    /** @var list<array{0: string, 1: PushMessage}> */
    public array $sent = [];

    /** @param list<string> $invalid */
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
