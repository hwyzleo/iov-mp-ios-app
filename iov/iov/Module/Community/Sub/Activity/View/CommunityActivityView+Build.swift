//
//  CommunityActivityView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import SwiftUI

extension CommunityActivityView {

    static func buildContainer(activityId: String,
                               exploreService: ExploreServiceProtocol = RealExploreService(),
                               communityService: CommunityServiceProtocol = RealCommunityService()) -> some MviContainer<CommunityActivityIntentProtocol, CommunityActivityModelStateProtocol> {
        let model = CommunityActivityModel()
        let intent = CommunityActivityIntent(model: model,
                                             activityId: activityId,
                                             exploreService: exploreService,
                                             communityService: communityService)
        let container = MviContainer(
            intent: intent as CommunityActivityIntentProtocol,
            model: model as CommunityActivityModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(activityId: String,
                      exploreService: ExploreServiceProtocol = RealExploreService(),
                      communityService: CommunityServiceProtocol = RealCommunityService()) -> some View {
        return CommunityActivityView(container: buildContainer(activityId: activityId,
                                                               exploreService: exploreService,
                                                               communityService: communityService))
    }
}
