//
//  RealmManager.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import RealmSwift
import KeychainAccess

///Realm存储管理
class RealmManager {
    let configuration: Realm.Configuration
    private var cachedRealm: Realm?
    
    private init(configuration: Realm.Configuration) {
        self.configuration = configuration
    }
    
    var realm: Realm {
        if let cached = cachedRealm {
            cached.refresh()
            return cached
        }
        do {
            let newRealm = try Realm(configuration: configuration)
            cachedRealm = newRealm
            return newRealm
        } catch {
            // 无法完成迁移时按安全策略删除本地库后重建（凭证丢失则要求重新登录）
            if let url = configuration.fileURL {
                try? FileManager.default.removeItem(at: url)
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + ".lock"))
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + ".management"))
            }
            if let recovered = try? Realm(configuration: configuration) {
                cachedRealm = recovered
                return recovered
            }
            fatalError("初始化 Realm 失败 (配置: \(configuration.fileURL?.lastPathComponent ?? "未知")): \(error)")
        }
    }
    
    func invalidateRealm() {
        cachedRealm = nil
    }
    
    // 获取或创建加密密钥
    private static func getEncryptionKey(for identifier: String) -> Data {
        let keychain = KeychainAccess.Keychain(service: "net.hwyz.iov.mp.app")
        let keyIdentifier = "realm_encryption_key_\(identifier)"
        
        if let existingKey = try? keychain.getData(keyIdentifier) {
            return existingKey
        } else {
            var encryptionKey = Data(count: 64)
            _ = encryptionKey.withUnsafeMutableBytes { bytes in
                SecRandomCopyBytes(kSecRandomDefault, 64, bytes.baseAddress!)
            }
            try? keychain.set(encryptionKey, key: keyIdentifier)
            return encryptionKey
        }
    }
    
    // MARK: - 用户
    private static let userConfig: Realm.Configuration = {
        let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("User.realm")
        let encryptionKey = getEncryptionKey(for: "user")
        
        let config = Realm.Configuration(
            fileURL: url,
            encryptionKey: encryptionKey,
            schemaVersion: 3, // 3：新增 userId / sessionId，旧 Token 字段仅供迁移
            migrationBlock: { migration, oldSchemaVersion in
                // 仅新增带默认值的字段，Realm 自动补齐
            },
            deleteRealmIfMigrationNeeded: false,
            objectTypes: [UserManager.self])
        return config
    }()
    public static let user: RealmManager = {
        return RealmManager(configuration: userConfig)
    }()
    
    // MARK: - 车辆
    private static let vehiclesConfig: Realm.Configuration = {
        let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Vehicles.realm")
        let encryptionKey = getEncryptionKey(for: "vehicles")
        
        let config = Realm.Configuration(
            fileURL: url,
            encryptionKey: encryptionKey,
            // IOS-APP-DSN-CR-021：VehiclePo 新增 5 个定位字段 + bodyImageUrl（均带默认值）
            schemaVersion: 3,
            migrationBlock: { migration, oldSchemaVersion in },
            // 禁止静默删库：2 → 3 若依赖 deleteRealmIfMigrationNeeded 会丢掉车辆列表与当前选中车辆
            deleteRealmIfMigrationNeeded: false,
            objectTypes: [VehiclePo.self])
        return config
    }()
    public static let vehicle: RealmManager = {
        return RealmManager(configuration: vehiclesConfig)
    }()

    /// 车辆库配置（测试 / 诊断用只读快照；不改变生命周期与文件路径）
    static var vehiclesConfiguration: Realm.Configuration {
        return vehiclesConfig
    }

    // MARK: - 远控未终态上下文（IOS-APP-DSN-CR-014 D-014-10）
    //
    // 独立文件 + 独立 schema：**只新增表**，不修改既有 `UserManager` / `VehiclePo` 结构，
    // 因此既有库不存在迁移风险（R-014-6）。TTL 由 `RemoteOperationRecoveryPolicy` 统一判定。
    private static let remoteControlConfig: Realm.Configuration = {
        let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RemoteControl.realm")
        let encryptionKey = getEncryptionKey(for: "remote_control")

        let config = Realm.Configuration(
            fileURL: url,
            encryptionKey: encryptionKey,
            schemaVersion: 1,
            migrationBlock: { _, _ in },
            deleteRealmIfMigrationNeeded: false,
            objectTypes: [PendingRemoteOperation.self])
        return config
    }()
    public static let remoteControl: RealmManager = {
        return RealmManager(configuration: remoteControlConfig)
    }()
    
}
