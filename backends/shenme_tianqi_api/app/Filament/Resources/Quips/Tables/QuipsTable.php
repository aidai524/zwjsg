<?php

namespace App\Filament\Resources\Quips\Tables;

use App\Filament\Resources\Quips\QuipResource;
use App\Models\Quip;
use Filament\Actions\Action;
use Filament\Actions\BulkAction;
use Filament\Actions\BulkActionGroup;
use Filament\Actions\DeleteAction;
use Filament\Actions\DeleteBulkAction;
use Filament\Actions\EditAction;
use Filament\Notifications\Notification;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Columns\TextColumn;
use Filament\Tables\Filters\SelectFilter;
use Filament\Tables\Table;
use Illuminate\Support\Collection;

class QuipsTable
{
    public static function configure(Table $table): Table
    {
        return $table
            ->defaultSort('id', 'desc')
            ->columns([
                TextColumn::make('id')->label('ID')->sortable(),
                TextColumn::make('trigger')->label('天气')->formatStateUsing(fn (string $state) => config("weather.quip_triggers.$state") ?? $state),
                TextColumn::make('level')->label('档位')->formatStateUsing(fn (int $state) => QuipResource::LEVELS[$state] ?? $state),
                TextColumn::make('text')->label('吐槽')->searchable()->wrap(),
                TextColumn::make('adm')->label('省份')->placeholder('全国'),
                TextColumn::make('source')->label('来源')->formatStateUsing(fn (string $state) => $state === 'user' ? '用户投稿' : '我们写的'),
                TextColumn::make('status')->label('状态')->badge()
                    ->formatStateUsing(fn (string $state) => QuipResource::STATUSES[$state] ?? $state)
                    ->color(fn (string $state) => match ($state) {
                        Quip::APPROVED => 'success',
                        Quip::PENDING => 'warning',
                        default => 'gray',
                    }),
                TextColumn::make('created_at')->label('添加')->dateTime('Y-m-d H:i')->sortable(),
            ])
            ->filters([
                SelectFilter::make('status')->label('状态')->options(QuipResource::STATUSES),
                SelectFilter::make('source')->label('来源')->options(['staff' => '我们写的', 'user' => '用户投稿']),
                SelectFilter::make('trigger')->label('天气')->options(config('weather.quip_triggers')),
                SelectFilter::make('level')->label('档位')->options(QuipResource::LEVELS),
            ])
            ->recordActions([
                self::review('approve', '通过', Quip::APPROVED, Heroicon::OutlinedCheck, 'success'),
                self::review('reject', '不通过', Quip::REJECTED, Heroicon::OutlinedXMark, 'gray'),
                EditAction::make(),
                DeleteAction::make(),
            ])
            ->toolbarActions([
                BulkActionGroup::make([
                    BulkAction::make('approveAll')->label('全部通过')->icon(Heroicon::OutlinedCheck)->requiresConfirmation()
                        ->action(function (Collection $records) {
                            $records->each(fn (Quip $q) => $q->update(['status' => Quip::APPROVED, 'reviewed_at' => now()]));
                            Notification::make()->title('通过了 '.$records->count().' 条')->success()->send();
                        }),
                    DeleteBulkAction::make(),
                ]),
            ]);
    }

    /** 审核投稿：通过就进文案库，马上能被挑中 */
    private static function review(string $name, string $label, string $status, Heroicon $icon, string $color): Action
    {
        return Action::make($name)
            ->label($label)
            ->icon($icon)
            ->color($color)
            ->visible(fn (Quip $record) => $record->status === Quip::PENDING)
            ->action(function (Quip $record) use ($status, $label) {
                $record->update(['status' => $status, 'reviewed_at' => now()]);
                Notification::make()->title("{$label}了")->success()->send();
            });
    }
}
