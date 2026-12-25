//
//  TestDriveFormView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

extension TestDriveFormView {

    static func buildContainer(mode: TestDriveTypes.Model.FormMode) -> some MviContainer<TestDriveFormIntentProtocol, TestDriveFormModelStateProtocol> {
        let model = TestDriveFormModel(mode: mode)
        let intent = TestDriveFormIntent(model: model, mode: mode)
        let container = MviContainer(
            intent: intent as TestDriveFormIntentProtocol,
            model: model as TestDriveFormModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(mode: TestDriveTypes.Model.FormMode) -> some View {
        return TestDriveFormView(container: buildContainer(mode: mode))
    }
}
