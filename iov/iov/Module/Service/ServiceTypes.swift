//
//  ServiceTypes.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

enum ServiceTypes {
    enum Intent {}
    enum Model {
        enum ContentState: Equatable {
            case loading
            case content
            case empty
            case error(ServiceFailure)
        }
    }
}
