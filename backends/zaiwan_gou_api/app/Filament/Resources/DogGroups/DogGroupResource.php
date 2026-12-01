<?php

namespace App\Filament\Resources\DogGroups;

use App\Filament\Resources\DogGroups\Pages\ListDogGroups;
use App\Filament\Resources\DogGroups\Tables\DogGroupsTable;
use App\Models\DogGroup;
use BackedEnum;
use Filament\Resources\Resource;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Table;
use Illuminate\Database\Eloquent\Model;

/** 群组：只能看；群名违规能重置，必要时能解散（群里的人、汪一下记录跟着删） */
class DogGroupResource extends Resource
{
    protected static ?string $model = DogGroup::class;

    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedUserGroup;

    protected static ?string $modelLabel = '群组';

    protected static ?string $pluralModelLabel = '群组';

    protected static ?int $navigationSort = 2;

    public static function table(Table $table): Table
    {
        return DogGroupsTable::configure($table);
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
            'index' => ListDogGroups::route('/'),
        ];
    }
}
