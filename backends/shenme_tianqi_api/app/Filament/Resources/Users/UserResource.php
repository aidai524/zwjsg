<?php

namespace App\Filament\Resources\Users;

use App\Filament\Resources\Users\Pages\ListUsers;
use App\Filament\Resources\Users\Pages\ViewUser;
use App\Filament\Resources\Users\Schemas\UserInfolist;
use App\Filament\Resources\Users\Tables\UsersTable;
use App\Models\User;
use BackedEnum;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Model;

/**
 * 用户：只能看，不能新建、改资料、删号（注销只能用户自己在 App 里做）。
 * 手机号一律打码；能做的只有清掉违规昵称（昵称是用户自己填的，关心群里家人看得到）。
 */
class UserResource extends Resource
{
    protected static ?string $model = User::class;

    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedUsers;

    protected static ?string $modelLabel = '用户';

    protected static ?string $pluralModelLabel = '用户';

    protected static ?int $navigationSort = 1;

    public static function infolist(Schema $schema): Schema
    {
        return UserInfolist::configure($schema);
    }

    public static function table(Table $table): Table
    {
        return UsersTable::configure($table);
    }

    public static function canCreate(): bool
    {
        return false;
    }

    public static function canEdit(Model $record): bool
    {
        return false;
    }

    public static function canDelete(Model $record): bool
    {
        return false;
    }

    public static function canDeleteAny(): bool
    {
        return false;
    }

    /** 13812345678 → 138****5678 */
    public static function maskPhone(?string $phone): string
    {
        if (blank($phone)) {
            return '—';
        }

        return strlen($phone) >= 7 ? substr($phone, 0, 3).'****'.substr($phone, -4) : '***';
    }

    /** 预设形象的名字（App 里 AvatarPreset 的 label，只给后台显示用） */
    private const PRESET_LABELS = [
        'ahoge' => '呆毛', 'bun' => '丸子头', 'long' => '长发', 'curly' => '卷毛',
        'buzz' => '寸头', 'bob' => '粉色短发', 'parted' => '中分',
    ];

    /** 用的什么形象：导入的照片形象优先 */
    public static function avatarLabel(User $user): string
    {
        return match (true) {
            filled($user->avatar_path) => '导入的形象',
            filled($user->avatar_preset) => '预设：'.(self::PRESET_LABELS[$user->avatar_preset] ?? $user->avatar_preset),
            default => '默认（呆毛）',
        };
    }

    /** 开着哪几种推送 */
    public static function pushLabel(User $user): string
    {
        $on = array_keys(array_filter([
            '早安' => $user->morning_push_on, '预警' => $user->alert_push_on, '变天' => $user->rain_alert_on ?? true,
        ]));

        return $on === [] ? '都关了' : implode('、', $on);
    }

    public static function getPages(): array
    {
        return [
            'index' => ListUsers::route('/'),
            'view' => ViewUser::route('/{record}'),
        ];
    }
}
