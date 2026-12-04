//
//  MallTypes.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

enum MallTypes {
    enum Intent {}
    enum Model {

        /// 首屏状态（只描述「首次加载 / 空 / 失败」；刷新失败走非阻塞提示）
        enum ContentState: Equatable {
            case loading
            case content
            case empty
            case error(MallFailure)
        }

        /// 频道主体（IOS-APP-DSN-CR-018 §26.5）
        enum ChannelBody: Equatable {
            /// 推荐：轮播 + 推荐位分页流 + 专题
            case recommend
            /// 分类：两级类目 + 商品列表
            case category
            /// 其它频道：商品列表
            case products
            /// 搜索：商品列表（忽略类目）
            case search
        }
    }
}
