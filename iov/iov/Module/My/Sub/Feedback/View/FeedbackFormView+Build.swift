//
//  FeedbackFormView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

extension FeedbackFormView {
    static func buildContainer(service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService) -> some MviContainer<FeedbackFormIntentProtocol, FeedbackFormModelStateProtocol> {
        let model = FeedbackFormModel()
        let intent = FeedbackFormIntent(model: model, service: service)
        let container = MviContainer(
            intent: intent as FeedbackFormIntentProtocol,
            model: model as FeedbackFormModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService) -> some View {
        FeedbackFormView(container: buildContainer(service: service))
    }
}
