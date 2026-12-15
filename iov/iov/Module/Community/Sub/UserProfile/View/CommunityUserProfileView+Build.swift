//
//  CommunityUserProfileView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

extension CommunityUserProfileView {

    static func buildContainer(userId: String,
                               service: CommunityServiceProtocol = RealCommunityService())
        -> some MviContainer<CommunityUserProfileIntentProtocol, CommunityUserProfileModelStateProtocol> {
        let model = CommunityUserProfileModel()
        let intent = CommunityUserProfileIntent(model: model, userId: userId, service: service)
        let container = MviContainer(
            intent: intent as CommunityUserProfileIntentProtocol,
            model: model as CommunityUserProfileModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(userId: String) -> some View {
        return CommunityUserProfileView(container: buildContainer(userId: userId))
    }
}
