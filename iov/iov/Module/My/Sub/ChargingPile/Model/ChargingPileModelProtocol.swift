//
//  ChargingPileModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

// MARK: - View State

protocol ChargingPileModelStateProtocol {
    var contentState: ChargingPileTypes.Model.ContentState { get }
}

// MARK: - Intent Action

protocol ChargingPileModelActionProtocol: MviModelActionProtocol {
}

// MARK: - Route

protocol ChargingPileModelRouterProtocol: MviModelRouterProtocol {
}
