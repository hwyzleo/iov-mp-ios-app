//
//  CommunityComposeView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import SwiftUI

extension CommunityComposeView {

    static func buildContainer(mode: CommunityComposeMode,
                               service: CommunityServiceProtocol = RealCommunityService()) -> some MviContainer<CommunityComposeIntentProtocol, CommunityComposeModelStateProtocol> {
        let model = CommunityComposeModel(mode: mode)
        let intent = CommunityComposeIntent(model: model, mode: mode, service: service)
        let container = MviContainer(
            intent: intent as CommunityComposeIntentProtocol,
            model: model as CommunityComposeModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(mode: CommunityComposeMode,
                      service: CommunityServiceProtocol = RealCommunityService()) -> some View {
        return CommunityComposeView(container: buildContainer(mode: mode, service: service))
    }
}
