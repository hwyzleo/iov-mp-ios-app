//
//  VehicleIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

protocol VehicleIntentProtocol : MviIntentProtocol {
    /// 点击扫描（未登录时先走登录门禁，不进入相机、不发请求）
    func onTapScan()
    /// 扫码结果（仅拿到最小待确认车辆信息，不代表已绑定）
    func onScanResult(payload: String)
    /// 登录完成（登录后续跑已扫到的 qrToken 一次）
    func onLoginCompleted()
    /// 登录取消 / 未完成（丢弃待续跑二维码，提示重新扫码）
    func onLoginCancelled()
    /// 扫码失败弹窗「重试」（复用同一次 qrToken）
    func onTapRetryScan()
    /// 扫码失败弹窗「去登录」（保留 qrToken 暂存，登录后续跑一次）
    func onTapScanLogin()
    /// 扫码失败弹窗「重新扫码」
    func onTapRescan()
    /// 关闭登录门禁提示
    func onDismissLoginHint()
    /// 前后台切换（后台停止轮询，回前台不自动重启）
    func onScenePhaseChange(isActive: Bool)
    /// 手动重试关系查询
    func onTapRefreshBinding()
    /// 用户确认绑定（同一次确认复用幂等键）
    func onConfirmBinding()
    /// 结果未知时刷新权威结果（按原 operationId / 幂等键）
    func onTapRefreshBindingResult()
    /// 关闭确认弹层（未成功则按取消处理，不删除已有关系）
    func onDismissBindingSheet()
    /// 关闭扫码失败提示
    func onDismissScanFailure()
    /// VehicleManager 数据变化（如 VSO 返回 VIN）后重新评估当前车辆上下文
    func onVehicleDataChanged()
    /// 点击订单详情
    func onTapOrderDetail()
    /// 点击上锁（LOCK，真实提交，二次确认）
    func onTapLock()
    /// 点击解锁（UNLOCK，真实提交，二次确认）
    func onTapUnlock()
    /// 车窗（P1/P2：入口存在但参数交互标 TBD-P12，不调接口）
    func onTapWindow(action: VehicleWindowAction)
    /// 点击寻车（FIND_VEHICLE，真实提交）
    func onTapFind()
    /// 空调（P1/P2：入口存在但参数交互标 TBD-P12，不调接口）
    func onTapClimate(action: VehicleClimateAction)
    /// 刷新车况快照（POST status/refresh → GET status）
    func onTapRefreshSnapshot()
    /// 刷新当前操作结果（只发 GET /operations，零 POST）
    func onTapRefreshOperation()
    /// 场景激活（冷启动 / 回前台）按 operationId 恢复
    func onAppBecomeActive()
    /// 确认高风险车控动作（确认 = 同一意图，复用同一幂等键）
    func onConfirmRemoteControl()
    /// 取消高风险车控动作（不产生请求、不消耗幂等键）
    func onCancelRemoteControl()
    /// 点击爱车页「3D」入口（仅 3D 可用时生效）
    func onTapBodyModel3d()
    /// 3D 查看页重试下载
    func onRetryBodyModel3dDownload()
    /// 关闭 3D 查看页
    func onDismissBodyModel3d()
}
