<?php

namespace App\Filament\Widgets;

use App\Services\AnalyticsReport;
use Filament\Widgets\ChartWidget;

/** 最近 30 天每天的结算卡分享率和做人天数占比（%） */
class RatesChart extends ChartWidget
{
    protected static ?int $sort = 3;

    protected ?string $heading = '最近 30 天：分享率和做人占比（%）';

    protected ?string $maxHeight = '260px';

    protected function getData(): array
    {
        $rows = app(AnalyticsReport::class)->series(30);
        $pct = fn (?float $v) => $v === null ? null : round($v * 100, 1);

        return [
            'datasets' => [
                ['label' => '结算卡分享率', 'data' => array_map($pct, array_column($rows, 'share_rate')), 'borderColor' => '#2F6BFF', 'backgroundColor' => '#2F6BFF'],
                ['label' => '做人天数占比', 'data' => array_map($pct, array_column($rows, 'human_ratio')), 'borderColor' => '#E5484D', 'backgroundColor' => '#E5484D'],
            ],
            'labels' => array_map(fn ($d) => substr($d, 5), array_column($rows, 'date')),
        ];
    }

    protected function getType(): string
    {
        return 'line';
    }
}
