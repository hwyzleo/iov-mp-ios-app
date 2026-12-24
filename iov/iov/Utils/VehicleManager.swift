//
//  VehicleManager.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/6.
//

import Foundation
import RealmSwift
import Combine

class VehicleManager: ObservableObject {
    
    static let shared = VehicleManager()
    
    /// 数据版本号：任何写操作（add/delete/clear/update/切换当前车）后自增。
    /// 视图通过订阅它来感知车辆数据变化，避免在 body 中读取非响应式单例导致界面不刷新。
    /// 只表示“数据变了”，不承载任何业务状态；读接口（getXxx）不会修改它，
    /// 因此在视图求值期读取不会产生发布（避免 "Publishing changes from within view updates"）。
    @Published private(set) var revision: Int = 0
    
    private var vehicles: Dictionary<String, VehiclePo> = [:]
    
    /// 当前选择的车辆订单
    private var currentVehicleId: String?
    
    private init() {
        for vehicle in getVehicles() {
            vehicles[vehicle.key] = vehicle.value
        }
    }
    
    /// 通知视图数据已变化（写操作后调用；保证在主线程发布）
    private func notifyChanged() {
        if Thread.isMainThread {
            revision &+= 1
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.revision &+= 1
            }
        }
    }
    
    /// 是否拥有车辆
    func hasVehicle() -> Bool {
        for vehicle in vehicles.values {
            if vehicle.type == .ACTIVATED {
                return true
            }
        }
        return false
    }
    
    /// 是否拥有订单
    func hasOrder() -> Bool {
        return !vehicles.isEmpty
    }

    /// 是否拥有未下单心愿单（购车配置草稿）
    func hasWishlist() -> Bool {
        for vehicle in vehicles.values {
            if vehicle.type == .WISHLIST {
                return true
            }
        }
        return false
    }
    
    /// 订购车辆
    class func order(orderNum: String) {
        let vehicle = VehiclePo()
        vehicle.type = .ORDER
        vehicle.id = orderNum
        let realm = RealmManager.vehicle.realm
        do {
            try realm.write {
                realm.add(vehicle, update: .modified)
            }
        } catch {
            print("Error saving vehicles: \(error)")
        }
        VehicleManager.shared.notifyChanged()
    }
    
    /// 更新车辆信息
    func update(vehicleSaleOrderList: [VehicleSaleOrder]) {
        clear()
        for (_, vehicleSaleOrder) in vehicleSaleOrderList.enumerated() {
            let type: VehicleType
            switch vehicleSaleOrder.orderState {
            case 100:
                type = .WISHLIST
            case 650, 900:
                type = .ACTIVATED
            default:
                type = .ORDER
            }
            add(seed: VehicleSeed(orderNum: vehicleSaleOrder.orderNo,
                                  type: type,
                                  subState: vehicleSaleOrder.orderState,
                                  displayName: vehicleSaleOrder.modelName ?? "",
                                  vin: vehicleSaleOrder.vin))
        }
        if !vehicles.isEmpty && (currentVehicleId == nil || !vehicles.keys.contains(currentVehicleId!)) {
            setCurrentVehicleId(id: vehicles.first!.key)
        }
        notifyChanged()
    }
    
    /// 更新我的车辆列表（合并心愿单和订单）
    ///
    /// IOS-APP-DSN-CR-021 §29.8：写入 5 个定位字段；`bodyImageUrl` 仅在定位未变化时保留
    /// （避免每次刷新列表都闪回营销图），定位变化即清空（旧图属于旧配置）。
    func update(myVehicleList: [MyVehicleVo]) {
        print("🔄 VehicleManager.update() - Received \(myVehicleList.count) vehicles from cloud")

        // 清空前快照「定位 + 最近可用车体图」，用于 list 刷新后的保留判定（纯函数）
        let previousBodyImages: [String: VehicleBodyPreservation.Previous] = vehicles.reduce(into: [:]) { result, entry in
            result[entry.key] = VehicleBodyPreservation.Previous(locator: entry.value.bodyLocator,
                                                                 bodyImageUrl: entry.value.storedBodyImageUrl)
        }
        
        // 先清除本地数据
        clear()
        
        // 验证是否真的清空了
        let realm = RealmManager.vehicle.realm
        let realmCount = realm.objects(VehiclePo.self).count
        print("🔄 VehicleManager.update() - Realm has \(realmCount) vehicles after clear()")
        
        if realmCount > 0 {
            print("⚠️ WARNING: Realm still has \(realmCount) vehicles after clear()! Forcing file deletion...")
            deleteRealmFile()
        }
        
        // 如果云端返回空列表，直接返回
        if myVehicleList.isEmpty {
            print("✅ VehicleManager.update() - Cloud returned empty list, local data cleared")
            notifyChanged()
            return
        }
        
        // 添加云端数据
        for myVehicle in myVehicleList {
            // 处理 displayName 为 nil 的情况
            let displayName = myVehicle.displayName ?? "未命名车辆"
            // OTD-VSO-DSN-CR-009 / CR-016：是否已交付并进入车辆场景以 state=650/900 为准，不依赖云端 type 是否映射
            let type = VehicleType.resolve(cloudType: myVehicle.type, state: myVehicle.state)
            let locator = myVehicle.bodyLocator
            add(seed: VehicleSeed(orderNum: myVehicle.id,
                                  type: type,
                                  subState: myVehicle.state,
                                  displayName: displayName,
                                  vin: myVehicle.vin,
                                  imageUrl: myVehicle.saleModelImages?.first,
                                  locator: locator,
                                  preservedBodyImageUrl: VehicleBodyPreservation.bodyImageUrl(previous: previousBodyImages[myVehicle.id],
                                                                                              newLocator: locator)))
        }
        
        // 设置当前车辆：多车场景下优先选中已激活车辆，保证切到车控页后操作对象正确
        if let activated = myVehicleList.first(where: {
            VehicleType.resolve(cloudType: $0.type, state: $0.state) == .ACTIVATED
        }) {
            setCurrentVehicleId(id: activated.id)
        } else if !vehicles.isEmpty {
            setCurrentVehicleId(id: vehicles.first!.key)
        }
        
        print("✅ VehicleManager.update() - Updated with \(vehicles.count) vehicles, currentVehicleId=\(currentVehicleId ?? "nil")")
        notifyChanged()
    }
    
    /// 更新细分状态
    func updateSubState(id: String, subState: Int) {
        let realm = RealmManager.vehicle.realm
        if let vehiclePo = realm.object(ofType: VehiclePo.self, forPrimaryKey: id) {
            do {
                try realm.write {
                    vehiclePo.subState = subState
                }
            } catch {
                print("Error update subState: \(error)")
            }
        }
        notifyChanged()
    }
    
    /// 添加车辆信息（IOS-APP-DSN-CR-021：参数收敛为 `VehicleSeed`，避免继续加长签名）
    func add(seed: VehicleSeed) {
        let vehicle = VehiclePo()
        vehicle.id = seed.orderNum
        vehicle.type = seed.type
        vehicle.subState = seed.subState
        vehicle.displayName = seed.displayName
        vehicle.vin = seed.vin?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        vehicle.imageUrl = seed.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let locator = seed.locator
        vehicle.configurationCode = locator.configurationCode ?? ""
        vehicle.modelCode = locator.modelCode ?? ""
        vehicle.variantCode = locator.variantCode ?? ""
        vehicle.optionCodesJson = VehiclePo.encodeOptionCodes(locator.optionCodes)
        vehicle.bodyColorOptionCode = locator.bodyColorOptionCode ?? ""
        // 列表刷新时保留最近一次可用车体图（定位未变化时由调用方传入）
        vehicle.bodyImageUrl = seed.preservedBodyImageUrl ?? ""
        let realm = RealmManager.vehicle.realm
        do {
            try realm.write {
                realm.add(vehicle, update: .modified)
                vehicles[seed.orderNum] = vehicle
            }
        } catch {
            print("Error saving vehicles: \(error)")
        }
        notifyChanged()
    }

    /// 写入最近一次可用的车体图地址（空 / 非法地址视为无可清除）。
    /// - Note: 只更新该字段，不触碰定位字段与营销图。
    func updateBodyImageUrl(vehicleId: String, bodyImageUrl: String?) {
        let normalized = VehicleBodyImageURL.isValid(bodyImageUrl) ? bodyImageUrl : nil
        guard let vehiclePo = vehicles[vehicleId] else { return }
        let newValue = normalized ?? ""
        guard vehiclePo.bodyImageUrl != newValue else { return }
        let realm = RealmManager.vehicle.realm
        do {
            try realm.write {
                vehiclePo.bodyImageUrl = newValue
            }
        } catch {
            print("Error update bodyImageUrl: \(error)")
            return
        }
        notifyChanged()
    }
    
    /// 删除车辆信息
    func delete(orderNum: String) {
        if let vehiclePo = vehicles[orderNum] {
            let realm = RealmManager.vehicle.realm
            do {
                try realm.write {
                    realm.delete(vehiclePo)
                    realm.refresh()
                }
            } catch {
                print("Error clear vehicles: \(error)")
            }
            vehicles.removeValue(forKey: orderNum)
            if orderNum == currentVehicleId {
                currentVehicleId = nil
                if !vehicles.isEmpty {
                    currentVehicleId = vehicles.first?.key
                }
            }
            notifyChanged()
        }
    }
    
    /// 设置当前选择的车辆
    func setCurrentVehicleId(id: String) {
        guard currentVehicleId != id else { return }
        currentVehicleId = id
        notifyChanged()
    }
    
    /// 获取当前选择的车辆ID
    /// - Note: 纯读接口，不修改任何状态（含 `@Published`），可安全地在视图 body 中调用
    func getCurrentVehicleId() -> String? {
        // 先检查内存缓存
        if let currentVehicleId, vehicles.keys.contains(currentVehicleId) {
            return currentVehicleId
        }
        
        // 缓存失效时回退到第一台车辆，但不回写 currentVehicleId（避免视图求值期发布）
        if hasOrder() {
            return vehicles.keys.first
        }
        
        return nil
    }
    
    /// 获取当前选择的车辆
    func getCurrentVehicle() -> VehiclePo? {
        guard let id = getCurrentVehicleId() else {
            return nil
        }
        return vehicles[id]
    }

    /// 爱车顶栏可切换车辆：已交付 / 已完成（`.ACTIVATED`）车辆，按订单号稳定排序。
    /// 订单 / 心愿单属于购车流程，不进入车控页切换列表。
    /// - Note: 纯读接口，不修改任何状态（含 `@Published`），可安全地在视图 body 中调用
    func getActivatedVehicles() -> [VehiclePo] {
        return vehicles.values
            .filter { $0.type == .ACTIVATED }
            .sorted { $0.id < $1.id }
    }
    
    /// 获取当前选择车辆的 VIN（缺失返回 nil；VSO 订单当前可能不返回 VIN）
    /// - Note: 纯读接口，不修改任何状态（含 `@Published`），可安全地在视图 body 中调用
    func getCurrentVin() -> String? {
        guard let vin = getCurrentVehicle()?.vin else { return nil }
        let trimmed = vin.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 当前车辆的车体图定位维度（IOS-APP-DSN-CR-021）；无车时为 `.empty`
    /// - Note: 纯读接口，不修改任何状态，可安全地在视图 body 中调用
    func getCurrentBodyLocator() -> VehicleBodyLocator {
        return getCurrentVehicle()?.bodyLocator ?? .empty
    }

    /// 当前车辆最近一次可用的车体图地址（非法/空返回 nil）
    /// - Note: 纯读接口，不修改任何状态，可安全地在视图 body 中调用
    func getCurrentBodyImageUrl() -> String? {
        return getCurrentVehicle()?.storedBodyImageUrl
    }

    /// 清除车辆（彻底清除，包括 Realm 文件）
    func clear() {
        let realm = RealmManager.vehicle.realm
        
        // 打印删除前的数据数量
        let beforeCount = realm.objects(VehiclePo.self).count
        print("🧹 VehicleManager.clear() - Before: \(beforeCount) vehicles in Realm")
        
        do {
            try realm.write {
                realm.delete(realm.objects(VehiclePo.self))
            }
        } catch {
            print("❌ Error deleting Realm objects: \(error)")
            // 删除失败时，尝试删除 Realm 文件
            deleteRealmFile()
        }
        
        // 验证删除是否成功
        RealmManager.vehicle.invalidateRealm()
        let realmAfter = RealmManager.vehicle.realm
        let afterCount = realmAfter.objects(VehiclePo.self).count
        print("🧹 VehicleManager.clear() - After: \(afterCount) vehicles in Realm")
        
        // 如果还有数据，强制删除文件
        if afterCount > 0 {
            print("⚠️ Realm delete failed, forcing file deletion")
            deleteRealmFile()
        }
        
        vehicles.removeAll()
        currentVehicleId = nil
        notifyChanged()
    }
    
    /// 强制删除 Realm 文件（最后的手段）
    private func deleteRealmFile() {
        guard let realmURL = RealmManager.vehicle.realm.configuration.fileURL else {
            return
        }
        
        do {
            // 删除 Realm 文件
            try FileManager.default.removeItem(at: realmURL)
            print("✅ Realm file deleted: \(realmURL.path)")
            
            // 删除相关文件（锁文件、管理文件等）
            let lockURL = realmURL.appendingPathExtension("lock")
            let managementURL = realmURL.deletingLastPathComponent().appendingPathComponent("Management")
            
            try? FileManager.default.removeItem(at: lockURL)
            try? FileManager.default.removeItem(at: managementURL)
            
            // 清除缓存，下次会创建新的 Realm
            RealmManager.vehicle.invalidateRealm()
        } catch {
            print("❌ Failed to delete Realm file: \(error)")
        }
    }
    
    /// 仅供 MockService 调试使用的车辆列表获取
    func getVehiclesForMock() -> [String: VehiclePo] {
        return vehicles
    }
    
    private func getVehicles() -> [String: VehiclePo] {
        let realm = RealmManager.vehicle.realm
        realm.refresh()
        let vehiclesResults = realm.objects(VehiclePo.self)
        var result: [String: VehiclePo] = [:]
        for vehicle in vehiclesResults {
            result[vehicle.id] = vehicle
        }
        self.vehicles = result
        return result
    }
    
}

/// 订单状态
enum OrderState: Int {
    /// 心愿单
    case WISHLIST = 100
    /// 意向金待支付
    case EARNEST_MONEY_UNPAID = 200
    /// 意向金已支付
    case EARNEST_MONEY_PAID = 210
    /// 定金待支付
    case DOWN_PAYMENT_UNPAID = 300
    /// 定金已支付
    case DOWN_PAYMENT_PAID = 310
    /// 安排生产
    case ARRANGE_PRODUCTION = 400
    /// 已分配车辆
    case ALLOCATION_VEHICLE = 450
    /// 发运申请
    case SHIPPING_APPLY = 470
    /// 待运输
    case PREPARE_TRANSPORT = 500
    /// 运输中
    case TRANSPORTING = 550
    /// 待交付
    case PREPARE_DELIVER = 600
    /// 已支付尾款
    case FINAL_PAYMENT_PAID = 620
    /// 已开票
    case INVOICED = 630
    /// 已交付
    case DELIVERED = 650
    /// 已完成（正常终态，OTD-VSO-DSN-CR-016 取代原 ACTIVATED(700)）
    case COMPLETED = 900
    /// 已取消（OTD-VSO-DSN-CR-005）
    case CANCEL = 950
    /// 已失效（小订单超时）
    case EXPIRED = 960
    /// 已关闭
    case CLOSED = 970

    /// 是否为终态（取消/失效/关闭），终态不应展示任何支付动作
    var isTerminal: Bool {
        switch self {
        case .CANCEL, .EXPIRED, .CLOSED: return true
        default: return false
        }
    }

    /// 当前状态是否允许重新发起支付（仅失效且云端次数未用尽）
    static let maxReopenCount = 2
}

/// 车辆类型
enum VehicleType: String, PersistableEnum {
    /// 已激活车辆
    case ACTIVATED
    /// 订单车辆
    case ORDER
    /// 心愿单车辆
    case WISHLIST
}

// MARK: - 云端数据 → 本地车辆类型（OTD-VSO-DSN-CR-009）

extension VehicleType {
    /// 云端 myVehicleList 条目到本地车辆类型的唯一判定入口。
    ///
    /// VSO 对订单固定返回 `type=ORDER`，订单是否已进入车辆场景只体现在 `state` 上，
    /// 因此类型判定以 state 为准，避免跨仓库强耦合；云端显式 `ACTIVATED` 同样生效。
    /// - Parameters:
    ///   - cloudType: 云端 `type` 字段（WISHLIST / ORDER / ACTIVATED）
    ///   - state: 云端 `state` 字段（订单状态值）
    /// - Note: OTD-VSO-DSN-CR-016 删除 700 激活态，650 已交付、900 已完成均属车辆场景。
    static func resolve(cloudType: String, state: Int) -> VehicleType {
        if cloudType == "WISHLIST" || state == OrderState.WISHLIST.rawValue {
            return .WISHLIST
        }
        if cloudType == "ACTIVATED" || state == OrderState.DELIVERED.rawValue || state == OrderState.COMPLETED.rawValue {
            return .ACTIVATED
        }
        return .ORDER
    }
}

/// 车辆持久化对象
@objcMembers
class VehiclePo: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var type: VehicleType = .ACTIVATED
    @Persisted var subState: Int = 0 // 细分状态，如 100:心愿单, 200:待支付定金, 201:待支付意向金, 300:已支付...
    @Persisted var vin: String = ""
    @Persisted var displayName: String = ""
    /// 车辆图片（VSO `myVehicleList.saleModelImages[0]`）；空串 = 无图（不渲染假图）
    @Persisted var imageUrl: String = ""

    // MARK: 车体图定位字段（OTD-VSO-DSN-CR-019 / IOS-APP-DSN-CR-021）；均带默认值，Realm 迁移自动补齐
    /// 配置编码；空串 = 缺失
    @Persisted var configurationCode: String = ""
    /// 车型编码；空串 = 缺失
    @Persisted var modelCode: String = ""
    /// 版本编码；空串 = 未定 / 通用
    @Persisted var variantCode: String = ""
    /// 选装 Option Code 列表的 JSON（`[String]`）；空串 = 无
    @Persisted var optionCodesJson: String = ""
    /// 车身颜色选装编码；空串 = 缺失
    @Persisted var bodyColorOptionCode: String = ""
    /// 最近一次可用的车体图地址（manifest 选出的 `imageUrl`）；空串 = 无
    @Persisted var bodyImageUrl: String = ""
}

extension VehiclePo {
    /// 持久化字段 → 归一化定位维度
    var bodyLocator: VehicleBodyLocator {
        return VehicleBodyLocator(configurationCode: configurationCode,
                                  modelCode: modelCode,
                                  variantCode: variantCode,
                                  optionCodes: Self.decodeOptionCodes(optionCodesJson),
                                  bodyColorOptionCode: bodyColorOptionCode)
    }

    /// 最近一次可用车体图（仅 http/https 合法地址）
    var storedBodyImageUrl: String? {
        return VehicleBodyImageURL.isValid(bodyImageUrl) ? bodyImageUrl : nil
    }

    static func encodeOptionCodes(_ codes: [String]?) -> String {
        guard let codes, !codes.isEmpty, let data = try? JSONEncoder().encode(codes) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func decodeOptionCodes(_ json: String) -> [String]? {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode([String].self, from: data)
    }
}

// MARK: - 车辆写入参数（IOS-APP-DSN-CR-021 §29.8）

/// `VehicleManager.add` 的参数收敏（避免继续加长位置参数）。
struct VehicleSeed {
    var orderNum: String
    var type: VehicleType
    var subState: Int = 0
    var displayName: String
    var vin: String? = nil
    var imageUrl: String? = nil
    /// 车体图定位维度（VSO `myVehicleList` 透出；订单/心愿单流程为空）
    var locator: VehicleBodyLocator = .empty
    /// 列表刷新时沿用的最近可用车体图（仅定位未变化时由 `VehicleBodyPreservation` 给出）
    var preservedBodyImageUrl: String? = nil
}
