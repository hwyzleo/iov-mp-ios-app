//
//  FeedbackListView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

extension FeedbackListView {
    static func buildContainer(service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService) -> some MviContainer<FeedbackListIntentProtocol, FeedbackListModelStateProtocol> {
        let model = FeedbackListModel()
        let intent = FeedbackListIntent(model: model, service: service)
        let container = MviContainer(
            intent: intent as FeedbackListIntentProtocol,
            model: model as FeedbackListModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService) -> some View {
        FeedbackListView(container: buildContainer(service: service))
    }
}
