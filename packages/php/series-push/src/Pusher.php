<?php

namespace Series\Push;

interface Pusher
{
    /** 给一个设备发一条推送。[$token] 是 iOS 的 deviceToken 或安卓阿里云推送的 deviceId */
    public function send(string $token, PushMessage $message): PushResult;
}
