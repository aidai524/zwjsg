<?php

namespace App\Filament\Resources\Quips\Schemas;

use App\Filament\Resources\Quips\QuipResource;
use Filament\Forms\Components\Select;
use Filament\Forms\Components\TextInput;
use Filament\Schemas\Schema;

class QuipForm
{
    public static function configure(Schema $schema): Schema
    {
        return $schema
            ->components([
                Select::make('trigger')->label('什么天气')->options(config('weather.quip_triggers'))->required(),
                Select::make('level')->label('档位')->options(QuipResource::LEVELS)->required()->default(1),
                TextInput::make('text')->label('吐槽')->required()->maxLength(config('weather.quip_submit.max_length'))
                    ->helperText('一句不超过 30 字，先信息后笑点；不拿身材、长相、性别、地域、收入开玩笑，不碰政治和时事，不改写预报结论')
                    ->columnSpanFull(),
                TextInput::make('adm')->label('只在这个省份出（可不填）')->placeholder('比如：广东省')->maxLength(64),
                Select::make('status')->label('状态')->options(QuipResource::STATUSES)->required()->default('approved'),
            ]);
    }
}
