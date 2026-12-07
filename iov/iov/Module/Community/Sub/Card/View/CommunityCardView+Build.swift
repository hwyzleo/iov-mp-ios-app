//
//  CommunityCardView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

import SwiftUI

extension CommunityCardView {

    static func buildContainer(cardId: String,
                               revisionId: String,
                               service: ExploreServiceProtocol = RealExploreService()) -> some MviContainer<CommunityCardIntentProtocol, CommunityCardModelStateProtocol> {
        let model = CommunityCardModel()
        let intent = CommunityCardIntent(model: model,
                                         cardId: cardId,
                                         revisionId: revisionId,
                                         service: service)
        let container = MviContainer(
            intent: intent as CommunityCardIntentProtocol,
            model: model as CommunityCardModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(cardId: String,
                      revisionId: String,
                      service: ExploreServiceProtocol = RealExploreService()) -> some View {
        return CommunityCardView(container: buildContainer(cardId: cardId,
                                                           revisionId: revisionId,
                                                           service: service))
    }

    /// 旧话题入口的兼容方法：缺少修订标识，按不可用处理
    static func build() -> some View {
        return build(cardId: "", revisionId: "")
    }
}
