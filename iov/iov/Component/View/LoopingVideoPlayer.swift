//
//  LoopingVideoPlayer.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-017 on 2026/12/3.
//
//  自动循环静音视频背景（IOS-APP-DSN-CR-017 §25.3 D-017-3 / D-017-5）
//
//  - `AVQueuePlayer` + `AVPlayerLooper`（同源模板 item 复制）实现无缝循环；
//  - 静音（`isMuted = true`），不提供播放控制与音量开关；
//  - 就绪回调 `onReady` 供上层隐藏封面底图；失败回调 `onFailure` 供上层回落占位；
//  - `updateUIView` 换 URL 时整体替换 item 并释放旧播放器（车型切换不串台）；
//  - URL 既可为远程地址，也可为 `VideoCache` 落盘的本地缓存文件（本地文件即时就绪，无重新拉流卡顿）；
//  - `dismantleUIView` / `isActive == false` 时停播并释放资源（离开车型页面即停）。
//

import AVFoundation
import SwiftUI

/// 视频播放配置（纯值类型，便于单测断言「自动播放 / 循环 / 静音」）
struct LoopingVideoPlaybackConfiguration: Equatable {
    /// 就绪后自动播放
    var autoPlay: Bool
    /// 循环播放
    var loop: Bool
    /// 静音播放
    var muted: Bool

    /// 唯一标准配置：自动播放 + 循环 + 静音
    static let standard = LoopingVideoPlaybackConfiguration(autoPlay: true,
                                                            loop: true,
                                                            muted: true)
}

/// 循环静音视频播放器（SwiftUI 包装 `AVPlayerLayer`）
struct LoopingVideoPlayer: UIViewRepresentable {
    let url: URL
    var configuration: LoopingVideoPlaybackConfiguration = .standard
    /// 是否为当前展示的媒体；`false` 时不建立播放（多车型 Tab 下只有选中车型播放）
    var isActive: Bool = true
    var onReady: (() -> Void)?
    var onFailure: (() -> Void)?

    func makeUIView(context: Context) -> LoopingVideoPlayerView {
        let view = LoopingVideoPlayerView()
        view.backgroundColor = .clear
        view.configure(url: url,
                       configuration: configuration,
                       isActive: isActive,
                       onReady: onReady,
                       onFailure: onFailure)
        return view
    }

    func updateUIView(_ uiView: LoopingVideoPlayerView, context: Context) {
        uiView.updateCallbacks(onReady: onReady, onFailure: onFailure)
        uiView.configure(url: url,
                         configuration: configuration,
                         isActive: isActive,
                         onReady: onReady,
                         onFailure: onFailure)
    }

    static func dismantleUIView(_ uiView: LoopingVideoPlayerView, coordinator: ()) {
        uiView.stop()
    }
}

/// `AVPlayerLayer` 承载视图：负责播放器生命周期，不含任何业务判断
final class LoopingVideoPlayerView: UIView {

    override static var layerClass: AnyClass { AVPlayerLayer.self }

    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var statusObservation: NSKeyValueObservation?

    private var currentURL: URL?
    private var configuration: LoopingVideoPlaybackConfiguration = .standard
    private var isActive = false
    private var onReady: (() -> Void)?
    private var onFailure: (() -> Void)?
    private var didReportReady = false

    // MARK: - 对外接口

    func updateCallbacks(onReady: (() -> Void)?, onFailure: (() -> Void)?) {
        self.onReady = onReady
        self.onFailure = onFailure
    }

    /// 幂等配置：URL / 配置 / 激活状态均未变化时不做任何重建
    func configure(url: URL,
                   configuration: LoopingVideoPlaybackConfiguration,
                   isActive: Bool,
                   onReady: (() -> Void)?,
                   onFailure: (() -> Void)?) {
        self.onReady = onReady
        self.onFailure = onFailure

        let needsRebuild = currentURL != url || self.configuration != configuration
        if needsRebuild {
            teardownPlayer()
            currentURL = url
            self.configuration = configuration
            buildPlayer(url: url, configuration: configuration)
        }
        self.isActive = isActive
        applyPlaybackState()
    }

    /// 停止播放并释放播放器（离开车型页面 / 视图销毁）
    func stop() {
        isActive = false
        applyPlaybackState()
        teardownPlayer()
        currentURL = nil
    }

    // MARK: - 播放器生命周期

    private func buildPlayer(url: URL, configuration: LoopingVideoPlaybackConfiguration) {
        let item = AVPlayerItem(url: url)
        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = configuration.muted
        // 本地缓存文件无需等待缓冲，命中缓存即秒播；远程流保留最小卡顿等待
        queuePlayer.automaticallyWaitsToMinimizeStalling = !url.isFileURL
        queuePlayer.actionAtItemEnd = .advance
        playerLayer.player = queuePlayer
        playerLayer.videoGravity = .resizeAspectFill
        if configuration.loop {
            looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
        } else {
            queuePlayer.replaceCurrentItem(with: item)
        }
        player = queuePlayer
        didReportReady = false

        statusObservation = queuePlayer.observe(\.currentItem?.status, options: [.initial, .new]) { [weak self] player, _ in
            guard let self else { return }
            switch player.currentItem?.status {
            case .readyToPlay:
                guard !self.didReportReady else { return }
                self.didReportReady = true
                self.applyPlaybackState()
                self.onReady?()
            case .failed:
                self.onFailure?()
            default:
                break
            }
        }
    }

    private func applyPlaybackState() {
        guard let player else { return }
        let ready = player.currentItem?.status == .readyToPlay
        if isActive {
            if configuration.autoPlay, ready {
                player.play()
            }
        } else {
            player.pause()
        }
    }

    private func teardownPlayer() {
        statusObservation?.invalidate()
        statusObservation = nil
        player?.pause()
        looper?.disableLooping()
        looper = nil
        player?.removeAllItems()
        playerLayer.player = nil
        player = nil
        didReportReady = false
    }

    // MARK: - 前后台 / 移出窗口即暂停，回到窗口再按激活状态恢复

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            player?.pause()
        } else {
            applyPlaybackState()
        }
    }
}
