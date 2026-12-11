//
//  CommunitySearchView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import SwiftUI

extension CommunitySearchView {

    static func buildContainer(service: ExploreServiceProtocol = RealExploreService(),
                               historyStore: ExploreSearchHistoryStore = ExploreSearchHistoryStore()) -> some MviContainer<CommunitySearchIntentProtocol, CommunitySearchModelStateProtocol> {
        let model = CommunitySearchModel()
        let intent = CommunitySearchIntent(model: model, service: service, historyStore: historyStore)
        let container = MviContainer(
            intent: intent as CommunitySearchIntentProtocol,
            model: model as CommunitySearchModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(service: ExploreServiceProtocol = RealExploreService(),
                      historyStore: ExploreSearchHistoryStore = ExploreSearchHistoryStore()) -> some View {
        return CommunitySearchView(container: buildContainer(service: service, historyStore: historyStore))
    }
}
