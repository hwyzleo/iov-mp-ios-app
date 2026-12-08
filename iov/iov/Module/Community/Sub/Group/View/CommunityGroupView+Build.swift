//
//  CommunityGroupView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

extension CommunityGroupView {

    static func buildContainer(groupId: String,
                               service: CommunityServiceProtocol = RealCommunityService()) -> some MviContainer<CommunityGroupIntentProtocol, CommunityGroupModelStateProtocol> {
        let model = CommunityGroupModel()
        let intent = CommunityGroupIntent(model: model, groupId: groupId, service: service)
        let container = MviContainer(
            intent: intent as CommunityGroupIntentProtocol,
            model: model as CommunityGroupModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(groupId: String,
                      service: CommunityServiceProtocol = RealCommunityService()) -> some View {
        return CommunityGroupView(container: buildContainer(groupId: groupId, service: service))
    }
}
