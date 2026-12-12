//
//  MyPostsView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import SwiftUI

extension MyPostsView {

    static func buildContainer(service: CommunityServiceProtocol = RealCommunityService(),
                               userIdProvider: @escaping () -> String? = { UserManager.getUser()?.userId })
        -> some MviContainer<MyPostsIntentProtocol, MyPostsModelStateProtocol> {
        let model = MyPostsModel()
        let intent = MyPostsIntent(model: model,
                                   service: service,
                                   userIdProvider: userIdProvider)
        let container = MviContainer(
            intent: intent as MyPostsIntentProtocol,
            model: model as MyPostsModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        return MyPostsView(container: buildContainer())
    }
}
