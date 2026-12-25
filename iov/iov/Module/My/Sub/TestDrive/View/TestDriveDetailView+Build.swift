//
//  TestDriveDetailView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

extension TestDriveDetailView {

    static func buildContainer(appointmentNo: String) -> some MviContainer<TestDriveDetailIntentProtocol, TestDriveDetailModelStateProtocol> {
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model, appointmentNo: appointmentNo)
        let container = MviContainer(
            intent: intent as TestDriveDetailIntentProtocol,
            model: model as TestDriveDetailModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build(appointmentNo: String) -> some View {
        return TestDriveDetailView(container: buildContainer(appointmentNo: appointmentNo))
    }
}
