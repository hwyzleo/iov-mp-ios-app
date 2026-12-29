//
//  FeedbackTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 反馈表单本地图片上传状态
enum FeedbackFormImageState: Equatable {
    case pending
    case uploading(objectId: String?)
    case uploaded(objectId: String, imageId: String)
    case failed(FeedbackFailure, objectId: String?)

    var objectId: String? {
        switch self {
        case .pending: return nil
        case let .uploading(objectId): return objectId
        case let .uploaded(objectId, _): return objectId
        case let .failed(_, objectId): return objectId
        }
    }

    var isUploaded: Bool {
        if case .uploaded = self { return true }
        return false
    }

    var isUploading: Bool {
        if case .uploading = self { return true }
        return false
    }

    var failure: FeedbackFailure? {
        if case let .failed(failure, _) = self { return failure }
        return nil
    }
}

/// 表单内单张截图（本地字节 + 上传状态）
struct FeedbackFormImage: Equatable, Identifiable {
    let id: String
    let data: Data
    let filename: String
    let contentType: String
    var state: FeedbackFormImageState
}

enum FeedbackTypes {

    enum Model {

        /// 表单页状态：editing / submitting / success(feedbackNo)
        enum FormContentState: Equatable {
            case editing
            case submitting
            case success(feedbackNo: String)
        }

        /// 我的反馈列表状态
        enum ListContentState: Equatable {
            case loading
            case content
            case empty
            case error(FeedbackFailure)
        }

        /// 反馈详情状态
        enum DetailContentState: Equatable {
            case loading
            case content
            case error(FeedbackFailure)
        }

        /// 表单本地提示（非阻塞）
        enum FormHint: Equatable {
            case validation(FeedbackValidationError)
            case imageRejection(FeedbackImageRejection)
            case failure(FeedbackFailure, resultUnknown: Bool)
            case imagesNotReady
        }
    }

    /// 分页口径：与服务端默认 10 / 上限 50 一致
    enum Paging {
        static let pageSize = FeedbackPaging.defaultPageSize
        static let maxPageSize = FeedbackPaging.maxPageSize
    }
}
