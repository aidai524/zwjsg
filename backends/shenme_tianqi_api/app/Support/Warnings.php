<?php

namespace App\Support;

use Carbon\CarbonImmutable;

/**
 * 预警的几条公共规则（严肃模式、预警推送、早安播报共用）：
 * - 蓝色及以下只显示横幅，其余（黄、橙、红，以及没见过的颜色）都算严肃：宁可严肃，也不能在预警时吐槽
 * - 推送里照登原文：标题不改写，另写明发布单位和发布时间
 */
final class Warnings
{
    /** 黄色及以上（严肃模式那几种） */
    public static function isSerious(array $warning): bool
    {
        return ! in_array($warning['color'] ?? '', config('weather.banner_colors'), true);
    }

    /** 严重程度：预警更新时比一比，升级了才再推。没见过的颜色当最严重的，免得漏推 */
    public static function rank(string $color): int
    {
        return match ($color) {
            'Yellow' => 1,
            'Orange' => 2,
            'Red' => 3,
            'Black' => 4,
            default => 5,
        };
    }

    /** “广州市气象台 11月6日 07:00 发布”：时间按预警原文带的时区写（就是当地时间） */
    public static function issued(array $warning): string
    {
        $sender = trim((string) ($warning['sender'] ?? '')) ?: '当地气象部门';
        $time = '';
        if (! empty($warning['pub_time'])) {
            try {
                $time = ' '.CarbonImmutable::parse($warning['pub_time'])->format('n月j日 H:i');
            } catch (\Throwable) {
                $time = '';
            }
        }

        return "{$sender}{$time} 发布";
    }

    /** 推送的标题：预警原文的标题；万一接口没给标题，用发布单位和预警名称拼一句，不编内容 */
    public static function title(array $warning): string
    {
        $title = trim((string) ($warning['title'] ?? ''));

        return $title !== '' ? $title : (trim((string) ($warning['sender'] ?? '')) ?: '当地气象部门').'发布'.($warning['type_name'] ?? '').'预警';
    }
}
