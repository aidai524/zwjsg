<?php

namespace App\Filament\Widgets;

use App\Services\AnalyticsReport;
use Filament\Widgets\ChartWidget;

/** 最近 30 天每天的决策卡点开率和晒卡率（%） */
class RatesChart extends ChartWidget
{
    protected static ?int $sort = 4;

    protected ?string $heading = '最近 30 天：决策卡点开率和晒卡率（%）';

    protected ?string $maxHeight = '260px';

    protected function getData(): array
    {
        $rows = app(AnalyticsReport::class)->series(30);
        $pct = fn (?float $v) => $v === null ? null : round($v * 100, 1);

        return [
            'datasets' => [
                ['label' => '决策卡点开率', 'data' => array_map($pct, array_column($rows, 'card_rate')), 'borderColor' => '#2F6BFF', 'backgroundColor' => '#2F6BFF'],
                ['label' => '晒卡率', 'data' => array_map($pct, array_column($rows, 'share_rate')), 'borderColor' => '#E5484D', 'backgroundColor' => '#E5484D'],
            ],
            'labels' => array_map(fn ($d) => substr($d, 5), array_column($rows, 'date')),
        ];
    }

    protected function getType(): string
    {
        return 'line';
    }
}
