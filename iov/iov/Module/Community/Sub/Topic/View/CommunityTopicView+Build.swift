//
//  CommunityTopicView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import SwiftUI

extension CommunityTopicView {

    static func buildContainer(topicId: String,
                               service: CommunityServiceProtocol = RealCommunityService()) -> some MviContainer<CommunityTopicIntentProtocol, CommunityTopicModelStateProtocol> {
        let model = CommunityTopicModel()
        let intent = CommunityTopicIntent(model: model, topicId: topicId, service: service)
        let container = MviContainer(
            intent: intent as CommunityTopicIntentProtocol,
            model: model as CommunityTopicModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(topicId: String,
                      name: String? = nil,
                      service: CommunityServiceProtocol = RealCommunityService()) -> some View {
        return CommunityTopicView(container: buildContainer(topicId: topicId, service: service), topicName: name)
    }
}
