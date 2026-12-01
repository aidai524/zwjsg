<?php

namespace Series\Push;

enum PushResult
{
    case Sent;

    /** 这个设备号作废了（卸载、换了推送证书）：从数据库删掉 */
    case InvalidToken;

    /** 没发出去（网络、配置、服务商出错），设备号还留着 */
    case Failed;
}
