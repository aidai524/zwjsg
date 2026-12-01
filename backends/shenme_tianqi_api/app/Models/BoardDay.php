<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** 全国鬼天气榜：某天某个城市的鬼值（前几名有 rank） */
class BoardDay extends Model
{
    protected $fillable = [
        'date', 'location_id', 'name', 'adm', 'score', 'rank', 'reasons',
        'temp_max', 'temp_min', 'text', 'cond', 'outfit', 'attributions',
    ];

    protected function casts(): array
    {
        return [
            'score' => 'integer',
            'rank' => 'integer',
            'reasons' => 'array',
            'temp_max' => 'integer',
            'temp_min' => 'integer',
            'attributions' => 'array',
        ];
    }
}
