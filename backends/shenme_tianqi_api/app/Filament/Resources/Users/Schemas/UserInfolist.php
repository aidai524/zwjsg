<?php

namespace App\Filament\Resources\Users\Schemas;

use App\Filament\Resources\Users\UserResource;
use App\Models\User;
use Filament\Infolists\Components\TextEntry;
use Filament\Schemas\Components\Section;
use Filament\Schemas\Schema;

class UserInfolist
{
    public static function configure(Schema $schema): Schema
    {
        return $schema
            ->components([
                Section::make('账号')->columns(3)->schema([
                    TextEntry::make('id')->label('ID'),
                    TextEntry::make('nickname')->label('昵称')->placeholder('没起名'),
                    TextEntry::make('phone')->label('手机号')->formatStateUsing(fn (?string $state) => UserResource::maskPhone($state)),
                    TextEntry::make('timezone')->label('时区'),
                    TextEntry::make('created_at')->label('注册')->dateTime('Y-m-d H:i'),
                ]),
                Section::make('设置和形象')->columns(3)->schema([
                    TextEntry::make('snark_level')->label('毒舌档位')
                        ->formatStateUsing(fn (?int $state) => ['正经', '损友', '毒舌'][$state ?? 1] ?? '—'),
                    TextEntry::make('temp_unit')->label('温度单位')
                        ->formatStateUsing(fn (?string $state) => $state === 'f' ? '华氏度' : '摄氏度'),
                    TextEntry::make('avatar')->label('形象')->state(fn (User $record) => UserResource::avatarLabel($record)),
                    TextEntry::make('push')->label('开着的推送')->state(fn (User $record) => UserResource::pushLabel($record)),
                    TextEntry::make('morning')->label('早安播报时间')
                        ->state(fn (User $record) => substr((string) $record->morning_push_weekday, 0, 5).'（工作日） / '.substr((string) $record->morning_push_weekend, 0, 5).'（周末）'),
                ]),
                Section::make('城市和关心群')->columns(3)->schema([
                    TextEntry::make('cities')->label('关注的城市')
                        ->state(fn (User $record) => $record->cities()->orderBy('sort')->pluck('name')->join('、') ?: '—')
                        ->columnSpan(2),
                    TextEntry::make('dex')->label('天气图鉴')
                        ->state(fn (User $record) => $record->dexUnlocks()->count().' / '.count(config('weather.dex'))),
                    TextEntry::make('groups')->label('加入的关心群')
                        ->state(fn (User $record) => $record->careGroups()->pluck('name')->join('、') ?: '—')
                        ->columnSpanFull(),
                ]),
            ]);
    }
}
