<?php

namespace App\Filament\Resources\CareGroups\Pages;

use App\Filament\Resources\CareGroups\CareGroupResource;
use Filament\Resources\Pages\ListRecords;

class ListCareGroups extends ListRecords
{
    protected static string $resource = CareGroupResource::class;
}
