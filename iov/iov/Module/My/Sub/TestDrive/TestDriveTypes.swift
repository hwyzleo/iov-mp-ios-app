//
//  TestDriveTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

enum TestDriveTypes {

    enum Model {

        /// 首屏状态：加载 / 内容 / 首屏错误（已有内容时的错误走 banner，不覆盖列表）
        enum ContentState: Equatable {
            case loading
            case content
            case error(CrmFailure)
        }

        /// 预约表单模式：创建 / 改期（复用表单，改期预填原单并可换门店/车系/日期/时段）
        enum FormMode: Equatable {
            case create
            case reschedule(appointmentNo: String)

            var isReschedule: Bool {
                if case .reschedule = self { return true }
                return false
            }

            var appointmentNo: String? {
                if case let .reschedule(appointmentNo) = self { return appointmentNo }
                return nil
            }
        }

        /// 表单校验错误（本地拦截零请求）
        struct ValidationError: Equatable {
            let field: FormField
            let messageKey: String
        }

        enum FormField: Hashable {
            case userName
            case phone
            case series
            case dealership
            case date
            case slot
            case hasLicense
        }

        /// 时段列表加载状态
        enum SlotState: Equatable {
            case idle
            case loading
            case content
            case error(CrmFailure)
        }
    }

    /// 分页口径：与服务端默认 10 / 上限 50 一致
    enum Paging {
        static let pageSize = CrmPaging.defaultPageSize
        static let maxPageSize = CrmPaging.maxPageSize
    }
}

// MARK: - 错误展示文案

extension CrmFailure {

    /// 可直接渲染的本地化文案（重复预约携带已存在预约单号）
    var messageText: String {
        if case let .duplicateAppointment(existingNo) = self, let existingNo = existingNo, !existingNo.isEmpty {
            return String(format: NSLocalizedString("crm_error_duplicate_appointment_with_no", comment: ""), existingNo)
        }
        return NSLocalizedString(messageKey, comment: "")
    }
}
