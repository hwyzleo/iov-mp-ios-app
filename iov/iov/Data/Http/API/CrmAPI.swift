//
//  CrmAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation
import Alamofire

/// 预约试驾域端点（IOS-APP-DSN-CR-043 §51.2）
enum CrmEndpoint: APIEndpoint {
    case metaDealerships(serviceType: String?, provinceCode: String?, cityCode: String?)
    case metaSeries(brandCode: String?)
    case metaSlots(dealershipCode: String, testDriveDate: String)
    case appointmentCreate(CrmTestDriveCreateRequest)
    case appointmentList(page: Int, size: Int)
    case appointmentDetail(appointmentNo: String)
    case appointmentCancel(appointmentNo: String, request: CrmTestDriveCancelRequest)
    case appointmentReschedule(appointmentNo: String, request: CrmTestDriveRescheduleRequest)

    var path: String {
        switch self {
        case .metaDealerships:
            return CrmAPI.crmBasePath + "/meta/dealerships"
        case .metaSeries:
            return CrmAPI.crmBasePath + "/meta/series"
        case .metaSlots:
            return CrmAPI.crmBasePath + "/meta/slots"
        case .appointmentCreate, .appointmentList:
            return CrmAPI.crmBasePath + "/appointments"
        case let .appointmentDetail(appointmentNo):
            return CrmAPI.crmBasePath + "/appointments/" + APIPath.encodePathSegment(appointmentNo)
        case let .appointmentCancel(appointmentNo, _):
            return CrmAPI.crmBasePath + "/appointments/" + APIPath.encodePathSegment(appointmentNo) + "/action/cancel"
        case let .appointmentReschedule(appointmentNo, _):
            return CrmAPI.crmBasePath + "/appointments/" + APIPath.encodePathSegment(appointmentNo) + "/action/reschedule"
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .appointmentCreate, .appointmentCancel, .appointmentReschedule:
            return .post
        default:
            return .get
        }
    }

    var parameters: Parameters {
        switch self {
        case let .metaDealerships(serviceType, provinceCode, cityCode):
            var query: Parameters = [:]
            if let serviceType = serviceType?.trimmingCharacters(in: .whitespacesAndNewlines), !serviceType.isEmpty {
                query["serviceType"] = serviceType
            }
            if let provinceCode = provinceCode?.trimmingCharacters(in: .whitespacesAndNewlines), !provinceCode.isEmpty {
                query["provinceCode"] = provinceCode
            }
            if let cityCode = cityCode?.trimmingCharacters(in: .whitespacesAndNewlines), !cityCode.isEmpty {
                query["cityCode"] = cityCode
            }
            return query
        case let .metaSeries(brandCode):
            var query: Parameters = [:]
            if let brandCode = brandCode?.trimmingCharacters(in: .whitespacesAndNewlines), !brandCode.isEmpty {
                query["brandCode"] = brandCode
            }
            return query
        case let .metaSlots(dealershipCode, testDriveDate):
            return [
                "dealershipCode": dealershipCode,
                "testDriveDate": testDriveDate
            ]
        case let .appointmentCreate(request):
            return request.parameters
        case let .appointmentList(page, size):
            return [
                "page": max(page, 0),
                "size": min(max(size, 1), CrmAPI.crmMaxPageSize)
            ]
        case .appointmentDetail:
            return [:]
        case let .appointmentCancel(_, request):
            return request.parameters
        case let .appointmentReschedule(_, request):
            return request.parameters
        }
    }
}

/// 预约试驾域 API 客户端（8 个端点，基础路径 `/api/mobile/crm/v1/test-drive`）
struct CrmAPI {

    static let crmBasePath = "/api/mobile/crm/v1/test-drive"
    static let crmDefaultPageSize = 10
    static let crmMaxPageSize = 50

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    func metaDealerships(serviceType: String? = nil,
                         provinceCode: String? = nil,
                         cityCode: String? = nil) async -> Result<TspManager.MetadataEnvelope<[CrmDealershipDTO]>, Error> {
        await client.sendWithMetadata(
            CrmEndpoint.metaDealerships(serviceType: serviceType, provinceCode: provinceCode, cityCode: cityCode),
            as: [CrmDealershipDTO].self)
    }

    func metaSeries(brandCode: String? = nil) async -> Result<TspManager.MetadataEnvelope<[CrmVehicleSeriesDTO]>, Error> {
        await client.sendWithMetadata(CrmEndpoint.metaSeries(brandCode: brandCode), as: [CrmVehicleSeriesDTO].self)
    }

    func metaSlots(dealershipCode: String, testDriveDate: String) async -> Result<TspManager.MetadataEnvelope<[CrmTestDriveSlotDTO]>, Error> {
        await client.sendWithMetadata(CrmEndpoint.metaSlots(dealershipCode: dealershipCode, testDriveDate: testDriveDate),
                                      as: [CrmTestDriveSlotDTO].self)
    }

    func appointmentCreate(_ request: CrmTestDriveCreateRequest) async -> Result<TspManager.MetadataEnvelope<CrmTestDriveAppointmentDTO>, Error> {
        await client.sendWithMetadata(CrmEndpoint.appointmentCreate(request), as: CrmTestDriveAppointmentDTO.self)
    }

    func appointmentList(page: Int,
                         size: Int = CrmAPI.crmDefaultPageSize) async -> Result<TspManager.MetadataEnvelope<CrmPageDTO<CrmTestDriveAppointmentDTO>>, Error> {
        await client.sendWithMetadata(CrmEndpoint.appointmentList(page: CrmPaging.clampPage(page),
                                                                  size: CrmPaging.clampPageSize(size)),
                                      as: CrmPageDTO<CrmTestDriveAppointmentDTO>.self)
    }

    func appointmentDetail(appointmentNo: String) async -> Result<TspManager.MetadataEnvelope<CrmTestDriveAppointmentDTO>, Error> {
        await client.sendWithMetadata(CrmEndpoint.appointmentDetail(appointmentNo: appointmentNo),
                                      as: CrmTestDriveAppointmentDTO.self)
    }

    func appointmentCancel(appointmentNo: String,
                           request: CrmTestDriveCancelRequest) async -> Result<TspManager.MetadataEnvelope<CrmTestDriveAppointmentDTO>, Error> {
        await client.sendWithMetadata(CrmEndpoint.appointmentCancel(appointmentNo: appointmentNo, request: request),
                                      as: CrmTestDriveAppointmentDTO.self)
    }

    func appointmentReschedule(appointmentNo: String,
                               request: CrmTestDriveRescheduleRequest) async -> Result<TspManager.MetadataEnvelope<CrmTestDriveAppointmentDTO>, Error> {
        await client.sendWithMetadata(CrmEndpoint.appointmentReschedule(appointmentNo: appointmentNo, request: request),
                                      as: CrmTestDriveAppointmentDTO.self)
    }
}
