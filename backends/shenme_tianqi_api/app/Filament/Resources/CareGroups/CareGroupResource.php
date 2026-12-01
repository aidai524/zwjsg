<?php

namespace App\Filament\Resources\CareGroups;

use App\Filament\Resources\CareGroups\Pages\ListCareGroups;
use App\Filament\Resources\CareGroups\Tables\CareGroupsTable;
use App\Models\CareGroup;
use BackedEnum;
use Filament\Resources\Resource;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Model;

/** 关心群：只能看；群名违规能重置，必要时能解散（群里的人、提醒记录跟着删）。看不到提醒的内容 */
class CareGroupResource extends Resource
{
    protected static ?string $model = CareGroup::class;

    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedHeart;

    protected static ?string $modelLabel = '关心群';

    protected static ?string $pluralModelLabel = '关心群';

    protected static ?int $navigationSort = 2;

    public static function table(Table $table): Table
    {
        return CareGroupsTable::configure($table);
    }

    public static function canCreate(): bool
    {
        return false;
    }

    public static function canEdit(Model $record): bool
    {
        return false;
    }

    public static function canDeleteAny(): bool
    {
        return false;
    }

    public static function getPages(): array
    {
        return [
            'index' => ListCareGroups::route('/'),
        ];
    }
}
