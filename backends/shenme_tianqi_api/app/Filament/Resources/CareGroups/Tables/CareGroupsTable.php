<?php

namespace App\Filament\Resources\CareGroups\Tables;

use App\Models\CareGroup;
use Filament\Actions\Action;
use Filament\Actions\DeleteAction;
use Filament\Notifications\Notification;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Builder;

class CareGroupsTable
{
    public static function configure(Table $table): Table
    {
        return $table
            ->modifyQueryUsing(fn (Builder $query) => $query->withCount('members')->with('owner'))
            ->defaultSort('id', 'desc')
            ->columns([
                TextColumn::make('id')->label('ID')->sortable(),
                TextColumn::make('name')->label('群名')->searchable(),
                TextColumn::make('members_count')->label('人数')->sortable(),
                TextColumn::make('owner.nickname')->label('群主')->placeholder('没起名'),
                TextColumn::make('created_at')->label('建群')->dateTime('Y-m-d H:i')->sortable(),
            ])
            ->recordActions([
                Action::make('resetName')
                    ->label('重置群名')
                    ->icon(Heroicon::OutlinedNoSymbol)
                    ->color('warning')
                    ->requiresConfirmation()
                    ->modalHeading('把群名改成默认的？')
                    ->modalDescription('群名违规时用。改成“关心群 #编号”，群主可以重新起。')
                    ->action(function (CareGroup $record) {
                        $record->update(['name' => self::defaultName($record)]);
                        Notification::make()->title('群名改好了')->success()->send();
                    }),
                DeleteAction::make()
                    ->label('解散')
                    ->modalHeading('解散这个群？')
                    ->modalDescription('群里的人都会被移出，提醒记录一起删掉，不能恢复。'),
            ]);
    }

    public static function defaultName(CareGroup $group): string
    {
        return "关心群 #{$group->id}";
    }
}
