//
//  MallPage+Build.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension MallPage {

    /// 返回具体 `MallModel`（而非协议）：首页子视图需要用 `@ObservedObject` 观察它才能随状态刷新。
    static func buildContainer(service: MallServiceProtocol = RealMallService(),
                               targetResolver: MallTargetResolver = MallTargetResolver()) -> some MviContainer<MallIntentProtocol, MallModel> {
        let model = MallModel()
        let intent = MallIntent(model: model, service: service, targetResolver: targetResolver)
        let container = MviContainer(
            intent: intent as MallIntentProtocol,
            model: model,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        MallPage(container: buildContainer())
    }
}
