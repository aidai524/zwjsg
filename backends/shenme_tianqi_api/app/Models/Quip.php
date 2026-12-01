<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\Cache;

/**
 * 一句吐槽（人工撰写：我们写的，或者用户投稿、后台审核通过的）。
 * 改了文案库（后台增删改、审核）就换一个缓存版本号，QuipPicker 马上用新的
 */
class Quip extends Model
{
    public const APPROVED = 'approved';

    public const PENDING = 'pending';

    public const REJECTED = 'rejected';

    protected $fillable = ['trigger', 'level', 'text', 'adm', 'source', 'user_id', 'status', 'reviewed_at'];

    protected function casts(): array
    {
        return ['level' => 'integer', 'reviewed_at' => 'datetime'];
    }

    protected static function booted(): void
    {
        $bump = fn () => Cache::forever('quips:version', (string) microtime(true));
        static::saved($bump);
        static::deleted($bump);
    }

    public static function cacheVersion(): string
    {
        return (string) Cache::get('quips:version', '0');
    }

    public function scopeApproved(Builder $q): Builder
    {
        return $q->where('status', self::APPROVED);
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
