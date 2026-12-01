<?php

namespace App\Filament\Resources\Quips\Pages;

use App\Filament\Resources\Quips\QuipResource;
use Filament\Actions\DeleteAction;
use Filament\Resources\Pages\EditRecord;

class EditQuip extends EditRecord
{
    protected static string $resource = QuipResource::class;

    protected function getHeaderActions(): array
    {
        return [DeleteAction::make()];
    }

    protected function mutateFormDataBeforeSave(array $data): array
    {
        return [...$data, 'adm' => filled($data['adm'] ?? null) ? $data['adm'] : null];
    }
}
