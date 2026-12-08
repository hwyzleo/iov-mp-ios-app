//
//  CommunityPostView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

extension CommunityPostView {

    static func buildContainer(postId: String,
                               service: CommunityServiceProtocol = RealCommunityService()) -> some MviContainer<CommunityPostIntentProtocol, CommunityPostModelStateProtocol> {
        let model = CommunityPostModel()
        let intent = CommunityPostIntent(model: model, postId: postId, service: service)
        let container = MviContainer(
            intent: intent as CommunityPostIntentProtocol,
            model: model as CommunityPostModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(postId: String,
                      service: CommunityServiceProtocol = RealCommunityService()) -> some View {
        return CommunityPostView(container: buildContainer(postId: postId, service: service))
    }
}
