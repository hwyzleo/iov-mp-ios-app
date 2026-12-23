//
//  VehicleOrderListView+Build.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import SwiftUI

extension VehicleOrderListView {

    static func buildContainer(service: MarketingServiceProtocol = AppDependencies.shared.marketingService)
        -> some MviContainer<VehicleOrderListIntentProtocol, VehicleOrderListModelStateProtocol> {
        let model = VehicleOrderListModel()
        let intent = VehicleOrderListIntent(model: model, service: service)
        let container = MviContainer(
            intent: intent as VehicleOrderListIntentProtocol,
            model: model as VehicleOrderListModelStateProtocol,
            modelChangePublisher: model.objectWillChange
        )
        return container
    }

    static func build() -> some View {
        return VehicleOrderListView(container: buildContainer())
    }
}
