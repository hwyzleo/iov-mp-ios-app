//
//  MyFollowingView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

extension MyFollowingView {

    static func buildContainer(service: CommunityServiceProtocol = RealCommunityService(),
                               userIdProvider: @escaping () -> String? = { UserManager.getUser()?.userId })
        -> some MviContainer<MyFollowingIntentProtocol, MyFollowingModelStateProtocol> {
        let model = MyFollowingModel()
        let intent = MyFollowingIntent(model: model,
                                       service: service,
                                       userIdProvider: userIdProvider)
        let container = MviContainer(
            intent: intent as MyFollowingIntentProtocol,
            model: model as MyFollowingModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        return MyFollowingView(container: buildContainer())
    }
}
