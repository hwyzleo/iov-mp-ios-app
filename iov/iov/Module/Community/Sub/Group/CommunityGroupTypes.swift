//
//  CommunityGroupTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

enum CommunityGroupTypes {
    enum Intent {}
    enum Model {}
}

extension CommunityGroupTypes.Model {
    enum ContentState: Equatable {
        case loading
        case content
        case error(CommunityFailure)
    }
}
