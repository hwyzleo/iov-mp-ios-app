//
//  FeedbackDetailView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

extension FeedbackDetailView {
    static func buildContainer(feedbackNo: String,
                               service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService) -> some MviContainer<FeedbackDetailIntentProtocol, FeedbackDetailModelStateProtocol> {
        let model = FeedbackDetailModel()
        let intent = FeedbackDetailIntent(model: model, feedbackNo: feedbackNo, service: service)
        let container = MviContainer(
            intent: intent as FeedbackDetailIntentProtocol,
            model: model as FeedbackDetailModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(feedbackNo: String,
                      service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService) -> some View {
        FeedbackDetailView(container: buildContainer(feedbackNo: feedbackNo, service: service))
    }
}
