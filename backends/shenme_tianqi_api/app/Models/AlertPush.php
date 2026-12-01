<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** 给谁推过哪条预警（只用来去重，30 天后删） */
class AlertPush extends Model
{
    protected $fillable = ['user_id', 'location_id', 'warning_id', 'color'];
}
