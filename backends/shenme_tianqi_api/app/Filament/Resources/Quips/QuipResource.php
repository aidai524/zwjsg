<?php

namespace App\Filament\Resources\Quips;

use App\Filament\Resources\Quips\Pages\CreateQuip;
use App\Filament\Resources\Quips\Pages\EditQuip;
use App\Filament\Resources\Quips\Pages\ListQuips;
use App\Filament\Resources\Quips\Schemas\QuipForm;
use App\Filament\Resources\Quips\Tables\QuipsTable;
use App\Models\Quip;
use BackedEnum;
use Filament\Resources\Resource;
use Filament\Schemas\Schema;
use Filament\Support\Icons\Heroicon;
use Filament\Tables\Table;

/**
 * 吐槽文案库（2026-12-01）：首页和早安播报的吐槽都从这里挑。文案必须人工撰写，不用 AI 生成、不改写预报结论；
 * 不拿身材、长相、性别、地域、收入开玩笑，不碰政治和时事。用户投稿先进“待审核”，在这里通过了才会出现
 */
class QuipResource extends Resource
{
    protected static ?string $model = Quip::class;

    protected static string|BackedEnum|null $navigationIcon = Heroicon::OutlinedChatBubbleBottomCenterText;

    protected static ?string $modelLabel = '吐槽';

    protected static ?string $pluralModelLabel = '吐槽文案';

    protected static ?int $navigationSort = 3;

    public const LEVELS = ['正经', '损友', '毒舌'];

    public const STATUSES = [Quip::APPROVED => '在用', Quip::PENDING => '待审核', Quip::REJECTED => '没通过'];

    public static function form(Schema $schema): Schema
    {
        return QuipForm::configure($schema);
    }

    public static function table(Table $table): Table
    {
        return QuipsTable::configure($table);
    }

    /** 待审核的投稿有几条，显示在左边菜单上 */
    public static function getNavigationBadge(): ?string
    {
        $pending = Quip::where('status', Quip::PENDING)->count();

        return $pending > 0 ? (string) $pending : null;
    }

    public static function getPages(): array
    {
        return [
            'index' => ListQuips::route('/'),
            'create' => CreateQuip::route('/create'),
            'edit' => EditQuip::route('/{record}/edit'),
        ];
    }
}
