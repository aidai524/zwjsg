<?php

namespace App\Filament\Resources\DogGroups\Pages;

use App\Filament\Resources\DogGroups\DogGroupResource;
use Filament\Resources\Pages\ListRecords;

class ListDogGroups extends ListRecords
{
    protected static string $resource = DogGroupResource::class;
}
