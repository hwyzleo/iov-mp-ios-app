//
//  TestDriveListView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

extension TestDriveListView {

    static func buildContainer() -> some MviContainer<TestDriveListIntentProtocol, TestDriveListModelStateProtocol> {
        let model = TestDriveListModel()
        let intent = TestDriveListIntent(model: model)
        let container = MviContainer(
            intent: intent as TestDriveListIntentProtocol,
            model: model as TestDriveListModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        return TestDriveListView(container: buildContainer())
    }
}
