<?php

namespace App\Filament\Resources\Users\Tables;

use App\Filament\Resources\Users\UserResource;
use App\Models\User;
use Filament\Actions\Action;
use Filament\Actions\ViewAction;
use Filament\Notifications\Notification;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class UsersTable
{
    public static function configure(Table $table): Table
    {
        return $table
            ->modifyQueryUsing(fn (Builder $query) => $query->withCount('dogGroups')->withMax('dailyRecords', 'date'))
            ->defaultSort('id', 'desc')
            ->columns([
                TextColumn::make('id')->label('ID')->sortable(),
                TextColumn::make('nickname')->label('昵称')->placeholder('没起名')->searchable(),
                TextColumn::make('phone')->label('手机号')
                    ->formatStateUsing(fn (?string $state) => UserResource::maskPhone($state))
                    ->searchable(),
                TextColumn::make('daily_goal_minutes')->label('每日目标')
                    ->formatStateUsing(fn (?int $state) => UserResource::goalLabel($state)),
                TextColumn::make('avatar')->label('形象')
                    ->state(fn (User $record) => UserResource::avatarLabel($record)),
                TextColumn::make('dog_groups_count')->label('群组')->sortable(),
                TextColumn::make('daily_records_max_date')->label('最近上报')->placeholder('没上报过')->sortable(),
                TextColumn::make('created_at')->label('注册')->dateTime('Y-m-d H:i')->sortable(),
            ])
            ->recordActions([
                ViewAction::make(),
                self::clearNickname(),
            ]);
    }

    /** 昵称违规：清掉，群里显示成“没起名的狗友”，用户可以重新起 */
    public static function clearNickname(): Action
    {
        return Action::make('clearNickname')
            ->label('清掉昵称')
            ->icon(Heroicon::OutlinedNoSymbol)
            ->color('danger')
            ->visible(fn (User $record) => filled($record->nickname))
            ->requiresConfirmation()
            ->modalHeading('清掉这个昵称？')
            ->modalDescription('昵称违规时用。清掉以后群里显示成“没起名的狗友”，用户可以重新起。')
            ->action(function (User $record) {
                $record->update(['nickname' => null]);
                Notification::make()->title('昵称清掉了')->success()->send();
            });
    }
}
