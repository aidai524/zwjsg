<?php

namespace App\Models;

use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory;

    protected $fillable = [
        'phone', 'wechat_openid', 'nickname', 'timezone', 'snark_level', 'temp_unit',
        'morning_push_on', 'morning_push_weekday', 'morning_push_weekend', 'alert_push_on',
        'avatar_path', 'avatar_preset', 'rain_alert_on',
    ];

    protected $hidden = ['wechat_openid', 'avatar_path'];

    protected function casts(): array
    {
        return [
            'snark_level' => 'integer',
            'morning_push_on' => 'boolean',
            'alert_push_on' => 'boolean',
            'rain_alert_on' => 'boolean',
        ];
    }

    public function cities(): HasMany
    {
        return $this->hasMany(UserCity::class);
    }

    public function homeCity(): HasOne
    {
        return $this->hasOne(UserCity::class)->where('is_home', true);
    }

    /** 能收推送的手机（登录后 App 登记，退出登录、注销时删） */
    public function pushDevices(): HasMany
    {
        return $this->hasMany(PushDevice::class);
    }

    public function careGroups(): BelongsToMany
    {
        return $this->belongsToMany(CareGroup::class, 'care_group_members')->withTimestamps();
    }

    public function dexUnlocks(): HasMany
    {
        return $this->hasMany(DexUnlock::class);
    }

    public function displayName(): string
    {
        return $this->nickname ?: '一位家人';
    }

    public function avatarUrl(): ?string
    {
        return $this->avatar_path ? Storage::disk(config('filesystems.avatar_disk'))->url($this->avatar_path) : null;
    }

    public function localToday(): string
    {
        return now($this->timezone)->toDateString();
    }

    /**
     * 记下今天打开过 App（用户本地日期，只记日期）。早安播报看它判断是不是连续 7 天没打开。
     * 一天只写一次库，也不改 updated_at
     */
    public function recordOpen(): void
    {
        $today = $this->localToday();
        // 刚注销的账号不能再存一遍（save 会把它插回去）
        if (! $this->exists || $this->last_opened_on === $today) {
            return;
        }
        static::withoutTimestamps(fn () => $this->forceFill(['last_opened_on' => $today])->save());
    }
}
