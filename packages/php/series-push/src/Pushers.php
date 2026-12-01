<?php

namespace Series\Push;

use Illuminate\Support\Facades\Log;

/**
 * 按配置（各后端 config/push.php）给每个平台选推送驱动：
 * - log：开发用，只写日志（默认）
 * - apns：iOS 直连苹果推送
 * - emas：安卓走阿里云移动推送
 */
final class Pushers
{
    public static function fromConfig(array $config, string $platform): Pusher
    {
        $driver = $config[$platform]['driver'] ?? 'log';

        return match ([$platform, $driver]) {
            ['ios', 'apns'] => new ApnsPusher(
                $config['apns']['key_id'] ?? null,
                $config['apns']['team_id'] ?? null,
                $config['apns']['bundle_id'] ?? null,
                $config['apns']['key_path'] ?? null,
                (bool) ($config['apns']['sandbox'] ?? false),
            ),
            ['android', 'emas'] => new EmasPusher(
                $config['emas']['access_key_id'] ?? null,
                $config['emas']['access_key_secret'] ?? null,
                $config['emas']['app_key'] ?? null,
                $config['emas']['endpoint'] ?? 'cloudpush.aliyuncs.com',
            ),
            default => self::log($platform, $driver),
        };
    }

    private static function log(string $platform, string $driver): Pusher
    {
        if ($driver !== 'log') {
            Log::error("[push] {$platform} 不认识推送驱动 {$driver}（iOS 只支持 log、apns，安卓只支持 log、emas），先只写日志");
        }

        return new LogPusher($platform);
    }
}
