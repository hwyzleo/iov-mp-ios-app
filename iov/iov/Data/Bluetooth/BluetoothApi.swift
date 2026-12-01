//
//  BluetoothApi.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//
//  ⚠️ 本文件原有的车控方法（unlock / lock / setWindow / setTrunk / findVehicle）已删除：
//  它们的 `isMock` 硬编码为 `true`，任何调用都会在 200ms 后返回「成功」，
//  属于 IOS-APP-DSN-CR-014 §13.3 明令禁止的「假成功」实现（D-1b 型缺陷）。
//
//  BLE 双通道口径见 Q-014-1：BLE 结果视为**本地执行结果**，不更新云端快照、不得声称云端已执行；
//  是否保留 BLE 车控入口待产品确认。确认后按 EDD/云端 BLE 契约另立 CR 实现，
//  且必须在界面区分标识（`remote_local_ble_badge`），禁止与云端远控结果混用。
//
//  `BluetoothManager`（扫描 / 连接 / 权益查询）保持不变，仍被「我的-权益」与启动流程使用。
//

import Foundation
