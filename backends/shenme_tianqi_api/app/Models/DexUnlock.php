<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** 天气图鉴的一条解锁记录：哪一项、哪天、在哪个城市（只有城市名） */
class DexUnlock extends Model
{
    protected $fillable = ['user_id', 'key', 'date', 'city'];
}
