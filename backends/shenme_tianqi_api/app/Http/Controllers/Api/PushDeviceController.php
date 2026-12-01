<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\PushDevice;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/**
 * 登记能收推送的手机（App 登录后、拿到设备号时调，之后每次打开 App 再登记一次）；退出登录前删掉。
 * 同一个设备号换账号登录就归新账号，旧账号不会再收到这台手机的推送。和“再玩我是狗”的一样。
 */
class PushDeviceController extends Controller
{
    public function update(Request $request): JsonResponse
    {
        $data = $request->validate([
            'platform' => ['required', Rule::in(PushDevice::PLATFORMS)],
            'token' => ['required', 'string', 'max:255'],
            'app_version' => ['nullable', 'string', 'max:20'],
        ]);
        PushDevice::updateOrCreate(
            ['platform' => $data['platform'], 'token' => $data['token']],
            ['user_id' => $request->user()->id, 'app_version' => $data['app_version'] ?? null],
        )->touch();

        return response()->json(['ok' => true]);
    }

    public function destroy(Request $request): JsonResponse
    {
        $data = $request->validate(['token' => ['required', 'string', 'max:255']]);
        $request->user()->pushDevices()->where('token', $data['token'])->delete();

        return response()->json(['ok' => true]);
    }
}
