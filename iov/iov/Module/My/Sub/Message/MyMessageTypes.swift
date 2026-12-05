//
//  MyMessageTypes.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

enum MyMessageTypes {
    enum Intent {}
    enum Model {

        /// 首屏状态：加载 / 未登录 / 内容 / 首屏错误（已有内容时的错误走 banner，不覆盖列表）
        enum ContentState: Equatable {
            case loading
            /// 未登录（零请求，等用户主动登录或首次自动门禁）
            case loginRequired
            case content
            case error(MessageError)
        }

        /// 分类导航项。
        ///
        /// `code == nil` 是客户端「全部」筛选入口，不是服务端分类；
        /// 服务端分类按接口返回顺序排列，本地不重排。
        struct CategoryChip: Identifiable, Equatable {
            let code: String?
            let title: String
            let unreadCount: Int64

            var id: String { code ?? "__all__" }
            var isAll: Bool { code == nil }
        }

        /// 详情弹层状态（`nil` 表示未打开）
        enum DetailState: Equatable {
            case loading
            case content(MessageItem)
            case error(MessageError)
        }

        /// 轻提示（自动消失，不阻塞列表）
        enum Toast: Equatable {
            case read
            case readAll(Int)
            case deleted

            var messageKey: String {
                switch self {
                case .read: return "message_read_done"
                case .readAll: return "message_read_all_done"
                case .deleted: return "message_deleted"
                }
            }

            /// 需要带数量的提示（`read-all` 的 data = 影响行数）
            var count: Int? {
                if case let .readAll(count) = self { return count }
                return nil
            }
        }
    }
}
