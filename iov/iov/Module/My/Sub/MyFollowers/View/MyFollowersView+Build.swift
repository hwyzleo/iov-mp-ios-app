//
//  MyFollowersView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

extension MyFollowersView {

    static func buildContainer(service: CommunityServiceProtocol = RealCommunityService(),
                               userIdProvider: @escaping () -> String? = { UserManager.getUser()?.userId })
        -> some MviContainer<MyFollowersIntentProtocol, MyFollowersModelStateProtocol> {
        let model = MyFollowersModel()
        let intent = MyFollowersIntent(model: model,
                                       service: service,
                                       userIdProvider: userIdProvider)
        let container = MviContainer(
            intent: intent as MyFollowersIntentProtocol,
            model: model as MyFollowersModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        return MyFollowersView(container: buildContainer())
    }
}
