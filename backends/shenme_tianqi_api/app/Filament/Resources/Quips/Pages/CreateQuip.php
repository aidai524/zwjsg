<?php

namespace App\Filament\Resources\Quips\Pages;

use App\Filament\Resources\Quips\QuipResource;
use Filament\Resources\Pages\CreateRecord;

class CreateQuip extends CreateRecord
{
    protected static string $resource = QuipResource::class;

    /** 后台写的是“我们写的” */
    protected function mutateFormDataBeforeCreate(array $data): array
    {
        return [...$data, 'source' => 'staff', 'adm' => filled($data['adm'] ?? null) ? $data['adm'] : null];
    }
}
