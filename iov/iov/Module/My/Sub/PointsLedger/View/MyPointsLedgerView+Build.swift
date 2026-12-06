//
//  MyPointsLedgerView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

extension MyPointsLedgerView {

    static func buildContainer() -> some MviContainer<MyPointsLedgerIntentProtocol, MyPointsLedgerModelStateProtocol> {
        let model = MyPointsLedgerModel()
        let intent = MyPointsLedgerIntent(model: model)
        let container = MviContainer(
            intent: intent as MyPointsLedgerIntentProtocol,
            model: model as MyPointsLedgerModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        return MyPointsLedgerView(container: buildContainer())
    }
}
