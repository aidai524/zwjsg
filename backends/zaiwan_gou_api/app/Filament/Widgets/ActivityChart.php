<?php

namespace App\Filament\Widgets;

use App\Services\AnalyticsReport;
use Filament\Widgets\ChartWidget;

/** 最近 30 天每天的活跃和新装 */
class ActivityChart extends ChartWidget
{
    protected static ?int $sort = 2;

    protected ?string $heading = '最近 30 天：活跃和新装';

    protected ?string $maxHeight = '260px';

    protected function getData(): array
    {
        $rows = app(AnalyticsReport::class)->series(30);

        return [
            'datasets' => [
                ['label' => '活跃', 'data' => array_column($rows, 'dau'), 'borderColor' => '#1B1B1F', 'backgroundColor' => '#1B1B1F'],
                ['label' => '新装', 'data' => array_column($rows, 'new'), 'borderColor' => '#E8A317', 'backgroundColor' => '#FFD23F'],
            ],
            'labels' => array_map(fn ($d) => substr($d, 5), array_column($rows, 'date')),
        ];
    }

    protected function getType(): string
    {
        return 'line';
    }
}
