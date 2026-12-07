//
//  CommunityCardTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

enum CommunityCardTypes {
    enum Intent {}
    enum Model {}
}

extension CommunityCardTypes.Model {
    enum ContentState: Equatable {
        case loading
        case content
        case error(ExploreFailure)
    }
}
