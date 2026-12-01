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
                    TextEntry::make('push')->label('能收推送的设备')
                        ->state(fn (User $record) => $record->pushDevices()->count().' 台'),
                ]),
                Section::make('设置和形象')->columns(3)->schema([
                    TextEntry::make('daily_goal_minutes')->label('每日目标')
                        ->formatStateUsing(fn (?int $state) => UserResource::goalLabel($state)),
                    TextEntry::make('remind_at')->label('结算卡提醒')->placeholder('—'),
                    TextEntry::make('avatar')->label('形象')->state(fn (User $record) => UserResource::avatarLabel($record)),
                    TextEntry::make('avatar_regen_left')->label('还能换几次拍照形象'),
                ]),
                Section::make('玩得怎么样')->columns(3)->schema([
                    TextEntry::make('records')->label('上报过几天')
                        ->state(fn (User $record) => $record->dailyRecords()->count().' 天'),
                    TextEntry::make('human')->label('其中做人')
                        ->state(fn (User $record) => $record->dailyRecords()->where('dog_percent', '<', config('dog.human_below'))->count().' 天'),
                    TextEntry::make('breeds')->label('收集的犬种')
                        ->state(fn (User $record) => $record->breeds()->count().' 种'),
                    TextEntry::make('groups')->label('加入的群')
                        ->state(fn (User $record) => $record->dogGroups()->pluck('name')->join('、') ?: '—')
                        ->columnSpanFull(),
                ]),
            ]);
    }
}
