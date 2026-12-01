<?php

namespace Series\Push;

/**
 * 一条推送：标题、正文，和点开后 App 要用的数据（只放 id 这类，不放隐私内容）。
 * [$channel] 是安卓的通知渠道（App 里建好的那个 id），[$collapseKey] 相同的推送只留最新一条
 * （iOS 是 apns-collapse-id，安卓是阿里云推送的 NotifyId）。
 */
final class PushMessage
{
    public function __construct(
        public readonly string $title,
        public readonly string $body,
        public readonly array $data = [],
        public readonly string $channel = 'default',
        public readonly ?string $collapseKey = null,
        public readonly int $ttlSeconds = 86400,
    ) {}
}
