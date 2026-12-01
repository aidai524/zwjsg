<?php

namespace App\Filament\Resources\Quips\Pages;

use App\Filament\Resources\Quips\QuipResource;
use Filament\Actions\CreateAction;
use Filament\Resources\Pages\ListRecords;

class ListQuips extends ListRecords
{
    protected static string $resource = QuipResource::class;

    protected function getHeaderActions(): array
    {
        return [CreateAction::make()->label('写一条')];
    }
}
