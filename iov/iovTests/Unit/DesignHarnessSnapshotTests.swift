//
//  DesignHarnessSnapshotTests.swift
//  iovTests
//
//  临时设计走查工具（IOS-APP-DSN-CR-019 视觉迭代用）：
//  用 ImageRenderer 把 `VehiclePage.Content` 渲染成 PNG，便于在没有导航路径时
//  直接查看爱车页真实排版；不参与功能验收断言。
//

import XCTest
import SwiftUI
@testable import iov

@MainActor
final class DesignHarnessSnapshotTests: XCTestCase {

    func testRenderVehiclePageContent() throws {
        let snapshot = SnapshotFieldPresenter.make(snapshot: Self.sampleSnapshot(),
                                                   capability: RemoteCapabilityGate.resolve(snapshot: nil))
        let content = VehiclePage.Content(intent: StubVehicleIntent(),
                                          imageUrl: nil,
                                          displayState: .bound,
                                          maskedVin: "LSGJA52U1NH****01",
                                          displayName: "IOV 越野版 4WD",
                                          snapshot: snapshot,
                                          onHowToBind: {})

        let renderer = ImageRenderer(content:
            VStack(spacing: AppTheme.layout.spacing) {
                content.vehicleContent()
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 20)
            .frame(width: 393)
            .background(AppTheme.colors.background)
        )
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else {
            return XCTFail("render failed")
        }
        let url = URL(fileURLWithPath: "/tmp/cr019-vehicle-page.png")
        try data.write(to: url)
        XCTAssertGreaterThan(data.count, 10_000)
    }

    // MARK: - 探索页走查（CR-020）

    func testRenderExplorePageContent() throws {
        let state = StubCommunityState(page: Self.sampleExplorePage())
        let root = CommunityPage.ContentView(intent: StubCommunityIntent(),
                                            page: state.page,
                                            channels: state.channels,
                                            selectedChannelCode: state.selectedChannelCode,
                                            contentState: state.contentState,
                                            loadingMoreComponentIds: state.loadingMoreComponentIds,
                                            lastRefreshedAt: state.lastRefreshedAt,
                                            isRefreshing: .constant(false))
            .frame(width: 390, height: 1180, alignment: .top)
            .preferredColorScheme(.dark)

        // ScrollView / TextField 在 ImageRenderer 下不参与布局，这里走 UIHostingController 真实层级
        let host = UIHostingController(rootView: root)
        host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 1180)
        host.view.backgroundColor = UIColor(AppTheme.colors.background)

        let window = UIWindow(frame: host.view.frame)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))

        let renderer = UIGraphicsImageRenderer(bounds: host.view.bounds)
        let image = renderer.image { context in
            host.view.layer.render(in: context.cgContext)
        }
        guard let data = image.pngData() else {
            return XCTFail("render failed")
        }
        try data.write(to: URL(fileURLWithPath: "/tmp/cr020-explore-page.png"))
        XCTAssertGreaterThan(data.count, 10_000)
    }

    // MARK: - 帖子详情头部走查（CR-028）

    func testRenderCommunityPostDetailHeader() throws {
        func image(_ index: Int) -> ExploreImageViewState {
            ExploreImageViewState(url: URL(string: "https://example.com/post-\(index).png"),
                                  width: index == 2 ? 900 : 1200,
                                  height: index == 2 ? 1200 : 800,
                                  mime: "image/png",
                                  size: 1024)
        }

        let post = ExplorePostItemViewState(id: "post-1",
                                            postId: "post-1",
                                            userId: "u-1",
                                            authorName: "hwyz_leo",
                                            authorAvatarURL: nil,
                                            content: "冬季自驾穿越高原路段，全程电驱扭矩输出稳定，沿途充电条件比预期好很多。",
                                            cover: nil,
                                            images: [image(1), image(2), image(3)],
                                            imageCount: 3,
                                            imageLayout: .threeColumns,
                                            topics: ["长途自驾", "冬季用车"],
                                            groupId: nil,
                                            viewCount: 128,
                                            likeCount: 12,
                                            commentCount: 3,
                                            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                                            target: .post(postId: "post-1"))

        let renderer = ImageRenderer(content:
            CommunityPostDetailHeader(post: post, accessibilityLabel: post.content)
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 20)
                .frame(width: 393)
                .background(AppTheme.colors.background)
        )
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else {
            return XCTFail("render failed")
        }
        try data.write(to: URL(fileURLWithPath: "/tmp/cr028-post-detail-header.png"))
        XCTAssertGreaterThan(data.count, 10_000)
    }

    // MARK: - 活动列表走查（CR-030）

    /// 左图右文（IMAGE_TEXT_LIST）：封面贴卡片左边缘并占满整行高度
    func testRenderActivityFeedList() throws {
        func image(_ index: Int) -> ExploreImageViewState {
            ExploreImageViewState(url: URL(string: "https://example.com/activity-\(index).png"),
                                  width: 1200,
                                  height: 800,
                                  mime: "image/png",
                                  size: 1024)
        }
        func item(_ index: Int, unavailable: Bool) -> ExploreActivityItemViewState {
            ExploreActivityItemViewState(id: "act-\(index)",
                                         activityId: "act-\(index)",
                                         title: "冬季雪地试驾体验营",
                                         summary: "全地形雪地模式深度体验，含专业教练带教与雪地救援演练。",
                                         cover: image(index),
                                         regionText: "长白山",
                                         startAt: Date(timeIntervalSince1970: 1_795_000_000),
                                         endAt: Date(timeIntervalSince1970: 1_797_000_000),
                                         phase: index == 1 ? .ongoing : .upcoming,
                                         likeCount: unavailable ? nil : 12,
                                         commentCount: unavailable ? nil : 3,
                                         interactionsUnavailable: unavailable,
                                         target: .activity(activityId: "act-\(index)"))
        }

        let feed = ExploreActivityFeedComponentViewState(style: .imageTextList,
                                                         columns: nil,
                                                         items: [item(1, unavailable: false),
                                                                 item(2, unavailable: true)],
                                                         total: 2,
                                                         page: 0,
                                                         size: 10,
                                                         hasMore: false)

        let renderer = ImageRenderer(content:
            CommunityPage.ActivityFeed(componentId: "activity-1",
                                       title: "活动",
                                       state: feed,
                                       isLoadingMore: false,
                                       action: { _ in },
                                       loadMore: {})
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 20)
                .frame(width: 393)
                .background(AppTheme.colors.background)
        )
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else {
            return XCTFail("render failed")
        }
        try data.write(to: URL(fileURLWithPath: "/tmp/cr030-activity-feed.png"))
        XCTAssertGreaterThan(data.count, 10_000)
    }

    private static func sampleExplorePage() -> ExplorePageViewState {
        func image(_ index: Int) -> ExploreImageViewState {
            ExploreImageViewState(url: URL(string: "https://example.com/\(index).png"),
                                  width: 1200,
                                  height: 800,
                                  mime: "image/png",
                                  size: 1024)
        }
        return ExplorePageViewState(
            schemaVersion: 1,
            channelCode: "recommend",
            channelName: "推荐",
            releaseId: "release-1",
            publishedAt: Date(),
            components: [
                ExploreComponentViewState(
                    id: "banner-1",
                    sortNo: 1,
                    title: "专题 · 冰雪试驾",
                    content: .cardGrid(ExploreCardGridComponentViewState(
                        style: .carousel,
                        intervalSeconds: 5,
                        items: [
                            ExploreCardItemViewState(id: "b1",
                                                     cardId: "b1",
                                                     revisionId: "rev-b1",
                                                     name: "尽享雪地之美",
                                                     summary: "全地形雪地模式深度体验",
                                                     cover: image(1),
                                                     images: [],
                                                     imageCount: 0,
                                                     imageLayout: nil,
                                                     target: .invalid),
                            ExploreCardItemViewState(id: "b2",
                                                     cardId: "b2",
                                                     revisionId: "rev-b2",
                                                     name: "高原穿越",
                                                     summary: "电驱扭矩高海拔依旧从容",
                                                     cover: image(4),
                                                     images: [],
                                                     imageCount: 0,
                                                     imageLayout: nil,
                                                     target: .invalid),
                            ExploreCardItemViewState(id: "b3",
                                                     cardId: "b3",
                                                     revisionId: "rev-b3",
                                                     name: "戈壁远征",
                                                     summary: "全地形模式解锁无人区",
                                                     cover: image(5),
                                                     images: [],
                                                     imageCount: 0,
                                                     imageLayout: nil,
                                                     target: .invalid)
                        ]
                    ))
                ),
                ExploreComponentViewState(
                    id: "topic-1",
                    sortNo: 2,
                    title: nil,
                    content: .cardGrid(ExploreCardGridComponentViewState(
                        style: .adaptiveGrid(columns: 4),
                        intervalSeconds: 5,
                        items: ["产品解读", "订购新车", "试驾有礼", "附近门店"].enumerated().map { index, name in
                            ExploreCardItemViewState(id: "t\(index)",
                                                     cardId: "t\(index)",
                                                     revisionId: "rev-t\(index)",
                                                     name: name,
                                                     summary: nil,
                                                     cover: image(10 + index),
                                                     images: [],
                                                     imageCount: 0,
                                                     imageLayout: nil,
                                                     target: .invalid)
                        }
                    ))
                ),
                ExploreComponentViewState(
                    id: "feed-1",
                    sortNo: 3,
                    title: nil,
                    content: .articleFeed(ExploreArticleFeedComponentViewState(
                        items: [
                            ExploreArticleCardViewState(
                                id: "a1",
                                sortNo: 1,
                                title: "旅途的最佳伴侣",
                                summary: "穿越川西雪山与高原峡谷，全地形模式从容应对每一段未知路况，电驱扭矩在海拔四千米依然澎湃稳定。",
                                authorName: "hwyz_leo",
                                authorAvatarURL: nil,
                                authorBadge: "车主",
                                displayAt: Date(timeIntervalSince1970: 1_795_000_000),
                                images: [image(2), image(3)],
                                imageCount: 2,
                                imageLayout: .twoColumns,
                                likeCount: 128,
                                commentCount: 34,
                                target: .invalid
                            )
                        ],
                        hasMore: false,
                        nextCursor: nil
                    ))
                )
            ]
        )
    }

    private static func sampleSnapshot() -> VehicleStatusSnapshotDTO {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        func field(_ code: String, _ value: Any?, _ type: String, _ unit: String?, _ quality: String = "VALID") -> VehicleSnapshotFieldDTO {
            VehicleSnapshotFieldDTO(fieldCode: code,
                                    value: value.map { AnyCodable(value: $0) },
                                    valueType: type,
                                    unit: unit,
                                    quality: quality,
                                    source: "VEHICLE_REPORT",
                                    collectedAt: nowMs - 20_000,
                                    receivedAt: nowMs - 19_000,
                                    expiresAt: nowMs + 40_000,
                                    reasonCode: nil)
        }
        return VehicleStatusSnapshotDTO(
            vin: "LSGJA52U1NH000001",
            snapshotAt: nowMs - 20_000,
            oldestCollectedAt: nowMs - 25_000,
            overallQuality: "FRESH",
            isRealtime: false,
            snapshotVersion: "v1",
            capabilities: VehicleSnapshotCapabilitiesDTO(version: "cap-v2",
                                                        supportedOperations: RemoteOperationType.allCases.map(\.rawValue),
                                                        supportedFields: Array(RemoteControlFieldCatalog.all),
                                                        unsupportedFields: []),
            fields: [
                field("BATTERY_SOC", 78, "INT", "PERCENT"),
                field("EV_RANGE", 512, "DECIMAL", "KILOMETER"),
                field("FUEL_LEVEL_PERCENT", 64, "INT", "PERCENT"),
                field("TOTAL_RANGE", 962, "DECIMAL", "KILOMETER"),
                field("LOCK_STATE", "LOCKED", "ENUM", nil),
                field("CLIMATE_CABIN_TEMP", 23.5, "DECIMAL", "CELSIUS")
            ]
        )
    }
}

// MARK: - 走查用空意图

struct StubVehicleIntent: VehicleIntentProtocol {
    func viewOnAppear() {}
    func onTapScan() {}
    func onScanResult(payload: String) {}
    func onLoginCompleted() {}
    func onLoginCancelled() {}
    func onTapRetryScan() {}
    func onTapScanLogin() {}
    func onTapRescan() {}
    func onDismissLoginHint() {}
    func onScenePhaseChange(isActive: Bool) {}
    func onTapRefreshBinding() {}
    func onConfirmBinding() {}
    func onTapRefreshBindingResult() {}
    func onDismissBindingSheet() {}
    func onDismissScanFailure() {}
    func onVehicleDataChanged() {}
    func onTapOrderDetail() {}
    func onTapLock() {}
    func onTapUnlock() {}
    func onTapWindow(action: VehicleWindowAction) {}
    func onTapFind() {}
    func onTapClimate(action: VehicleClimateAction) {}
    func onTapRefreshSnapshot() {}
    func onTapRefreshOperation() {}
    func onAppBecomeActive() {}
    func onConfirmRemoteControl() {}
    func onCancelRemoteControl() {}
    func onTapBodyModel3d() {}
    func onRetryBodyModel3dDownload() {}
    func onDismissBodyModel3d() {}
}

// MARK: - 探索页走查用空意图 / 空状态

final class StubCommunityState: CommunityModelStateProtocol {
    let channels: [ExploreChannelViewState] = [
        ExploreChannelViewState(code: "recommend", name: "推荐", sortNo: 1),
        ExploreChannelViewState(code: "activity", name: "活动", sortNo: 2),
        ExploreChannelViewState(code: "place", name: "此地", sortNo: 3)
    ]
    let selectedChannelCode: String? = "recommend"
    let contentState: ExploreContentState = .content
    let isRefreshing = false
    let page: ExplorePageViewState?
    let lastRefreshedAt: Date? = nil
    let presentationError: ExplorePresentationError? = nil
    let followingUserIds: Set<String> = []
    let followError: CommunityFailure? = nil
    let loadingMoreComponentIds: Set<String> = []

    init(page: ExplorePageViewState?) {
        self.page = page
    }
}

struct StubCommunityIntent: CommunityIntentProtocol {
    func viewOnAppear() {}
    func refresh() {}
    func retry() {}
    func selectChannel(code: String) {}
    func loadMore(componentId: String) {}
    func onTapItem(target: ExploreTargetViewState) {}
    func onTapUser(_ userId: String) {}
    func onTapTopic(topicId: String, name: String?) {}
    func retryPresentationError() {}
    func dismissPresentationError() {}
    func onTapSearch() {}
    func onTapPublish() {}
    func onTapFollow(userId: String) {}
    func dismissFollowError() {}
}
