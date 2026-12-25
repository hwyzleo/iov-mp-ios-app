//
//  RealCrmService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

/// 预约试驾真实服务实现：唯一网络出口为 `CrmAPI`，失败统一映射为 `CrmFailure`。
///
/// 不提供 mock 实现：源码扫描用例守护「无 mock 成功路径」。
/// 空 `dealershipCode` / `slotCode` / `appointmentNo` 本地拦截零请求。
final class RealCrmService: CrmServiceProtocol {

    private let api: CrmAPI

    init(api: CrmAPI = AppDependencies.shared.crmAPI) {
        self.api = api
    }

    // MARK: - 元数据

    func loadDealerships(serviceType: String? = nil,
                         provinceCode: String? = nil,
                         cityCode: String? = nil,
                         completion: @escaping (Result<[CrmDealershipDTO], CrmFailure>) -> Void) {
        Task { @MainActor in
            let result = await api.metaDealerships(serviceType: serviceType,
                                                   provinceCode: provinceCode,
                                                   cityCode: cityCode)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(items):
                completion(.success(items.filter { $0.isValid }))
            }
        }
    }

    func loadSeries(brandCode: String? = nil,
                    completion: @escaping (Result<[CrmVehicleSeriesDTO], CrmFailure>) -> Void) {
        Task { @MainActor in
            let result = await api.metaSeries(brandCode: brandCode)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(items):
                completion(.success(items.filter { $0.isValid }))
            }
        }
    }

    func loadSlots(dealershipCode: String,
                   testDriveDate: String,
                   completion: @escaping (Result<[CrmTestDriveSlotDTO], CrmFailure>) -> Void) {
        let dealership = CrmValidation.trimmed(dealershipCode)
        let date = CrmValidation.trimmed(testDriveDate)
        guard !dealership.isEmpty, !date.isEmpty else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        Task { @MainActor in
            let result = await api.metaSlots(dealershipCode: dealership, testDriveDate: date)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(items):
                completion(.success(items.filter { $0.isValid }))
            }
        }
    }

    // MARK: - 预约

    func createAppointment(_ request: CrmTestDriveCreateRequest,
                           completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        let userName = CrmValidation.trimmed(request.userName)
        let phone = CrmValidation.trimmed(request.phone)
        let seriesCode = CrmValidation.trimmed(request.seriesCode)
        let dealershipCode = CrmValidation.trimmed(request.dealershipCode)
        let testDriveDate = CrmValidation.trimmed(request.testDriveDate)
        let slotCode = CrmValidation.trimmed(request.slotCode)
        guard !userName.isEmpty, !phone.isEmpty, !seriesCode.isEmpty,
              !dealershipCode.isEmpty, !testDriveDate.isEmpty, !slotCode.isEmpty else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        let normalized = CrmTestDriveCreateRequest(userName: userName,
                                                   phone: phone,
                                                   seriesCode: seriesCode,
                                                   dealershipCode: dealershipCode,
                                                   testDriveDate: testDriveDate,
                                                   slotCode: slotCode,
                                                   remark: request.remark,
                                                   hasLicense: request.hasLicense)
        Task { @MainActor in
            let result = await api.appointmentCreate(normalized)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(appointment):
                guard appointment.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(appointment))
            }
        }
    }

    func loadAppointments(page: Int,
                          size: Int,
                          completion: @escaping (Result<CrmPageDTO<CrmTestDriveAppointmentDTO>, CrmFailure>) -> Void) {
        Task { @MainActor in
            let result = await api.appointmentList(page: CrmPaging.clampPage(page),
                                                   size: CrmPaging.clampPageSize(size))
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case var .success(pageBean):
                // 缺 appointmentNo 的条目无法作为分页去重键，直接剔除
                pageBean.items = pageBean.items.filter { $0.isValid }
                completion(.success(pageBean))
            }
        }
    }

    func loadAppointmentDetail(appointmentNo: String,
                               completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        let no = CrmValidation.trimmed(appointmentNo)
        guard !no.isEmpty else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        Task { @MainActor in
            let result = await api.appointmentDetail(appointmentNo: no)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(appointment):
                guard appointment.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(appointment))
            }
        }
    }

    func cancelAppointment(appointmentNo: String,
                           cancelReason: String?,
                           completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        let no = CrmValidation.trimmed(appointmentNo)
        guard !no.isEmpty else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        let request = CrmTestDriveCancelRequest(cancelReason: cancelReason)
        Task { @MainActor in
            let result = await api.appointmentCancel(appointmentNo: no, request: request)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(appointment):
                guard appointment.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(appointment))
            }
        }
    }

    func rescheduleAppointment(appointmentNo: String,
                               request: CrmTestDriveRescheduleRequest,
                               completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        let no = CrmValidation.trimmed(appointmentNo)
        let date = CrmValidation.trimmed(request.testDriveDate)
        let slotCode = CrmValidation.trimmed(request.slotCode)
        guard !no.isEmpty, !date.isEmpty, !slotCode.isEmpty else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        let normalized = CrmTestDriveRescheduleRequest(testDriveDate: date,
                                                       slotCode: slotCode,
                                                       remark: request.remark,
                                                       dealershipCode: request.dealershipCode,
                                                       seriesCode: request.seriesCode)
        Task { @MainActor in
            let result = await api.appointmentReschedule(appointmentNo: no, request: normalized)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(appointment):
                guard appointment.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(appointment))
            }
        }
    }

    // MARK: - 包络解析

    private func decodeEnvelope<T>(_ result: Result<TspManager.MetadataEnvelope<T>, Error>,
                                   missingAs: CrmFailure) -> Result<T, CrmFailure> where T: Codable {
        switch result {
        case let .failure(error):
            return .failure(CrmFailure.from(error: error))
        case let .success(payload):
            if payload.metadata.statusCode == 401 {
                return .failure(.unauthorized)
            }
            let response = payload.response
            guard response.isSuccess else {
                return .failure(CrmFailure.from(statusCode: payload.metadata.statusCode,
                                                code: response.code,
                                                message: response.message))
            }
            guard let data = response.data else {
                return .failure(missingAs)
            }
            return .success(data)
        }
    }
}
