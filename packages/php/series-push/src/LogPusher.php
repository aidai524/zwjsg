<?php

namespace Series\Push;

use Illuminate\Support\Facades\Log;

/** 开发用：不真的推送，只写日志（设备号只记后 6 位） */
final class LogPusher implements Pusher
{
    public function __construct(private string $platform) {}

    public function send(string $token, PushMessage $message): PushResult
    {
        Log::info("[push] {$this->platform} 推送（log 驱动，没真的发）", [
            'device' => '…'.substr($token, -6),
            'title' => $message->title,
            'body' => $message->body,
            'data' => $message->data,
        ]);

        return PushResult::Sent;
    }
}
