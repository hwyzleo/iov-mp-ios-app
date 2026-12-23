//
//  CommunityLocationPickerView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import SwiftUI
import MapKit
import CoreLocation

/// 地图选点页（IOS-APP-DSN-CR-039 §47.5）。
///
/// 原生 MapKit（无三方 SDK / Key / SK）：
/// - `MKLocalSearch` 关键词搜索；
/// - `MKMapView` 拖动选点（中心固定图钉）+ `CLGeocoder` 逆地理取名称 / 地址；
/// - 「当前位置」单次定位（未授权不崩溃、可纯搜索选点）；
/// - 确认回传 `CommunityPostLocation(poiId: "", name, address, coordinate, coordType: GCJ-02)`。
struct CommunityLocationPickerView: View {

    let initialLocation: CommunityPostLocation?
    let onConfirm: (CommunityPostLocation) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = CommunityLocationPickerModel()
    @State private var query: String = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_location_title, action: { dismiss() })
            searchBar

            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                    mapSection
                    selectionSection
                    resultsSection
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            confirmBar
        }
        .background(AppTheme.colors.background)
        .appScreenBackground()
        .onAppear {
            model.configure(initialLocation: initialLocation)
            model.autoLocateIfNeeded()
        }
    }

    // MARK: - 搜索栏

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                AppIcon(systemName: "magnifyingglass", size: 16, tint: AppTheme.colors.textTertiary)

                TextField(L10n.community_location_search_placeholder, text: $query)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .tint(AppTheme.colors.brand)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { runSearch() }

                if !query.isEmpty {
                    Button(action: {
                        query = ""
                        model.clearSearch()
                    }) {
                        AppIcon(systemName: "xmark.circle.fill", size: 16, tint: AppTheme.colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )

            Button(action: { runSearch() }) {
                Text(L10n.community_location_search)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(AppTheme.colors.onBrand)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(AppTheme.colors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 8)
    }

    private func runSearch() {
        searchFocused = false
        model.search(query: query)
    }

    // MARK: - 地图

    private var mapSection: some View {
        ZStack {
            CommunityLocationMapView(center: model.cameraCenter,
                                     centerToken: model.cameraToken) { coordinate in
                model.mapCenterChanged(latitude: coordinate.latitude, longitude: coordinate.longitude)
            }

            // 中心固定图钉：尖端指向地图中心
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(AppTheme.colors.background)
                        .frame(width: 34, height: 34)
                    AppIcon(systemName: "mappin", size: 26, tint: AppTheme.colors.brand)
                }
                Rectangle()
                    .fill(AppTheme.colors.brand)
                    .frame(width: 1, height: 8)
            }
            .offset(y: -21)
            .allowsHitTesting(false)
        }
        .frame(height: 240)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .overlay(alignment: .bottomTrailing) {
            Button(action: { model.requestCurrentLocation() }) {
                HStack(spacing: 6) {
                    if model.isLocating {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                            .scaleEffect(0.8)
                    } else {
                        AppIcon(systemName: "location.fill", size: 14, tint: AppTheme.colors.brand)
                    }
                    Text(L10n.community_location_current)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AppTheme.colors.surface1)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
            }
            .buttonStyle(.plain)
            .disabled(model.isLocating)
            .padding(10)
        }
    }

    // MARK: - 当前选择

    @ViewBuilder
    private var selectionSection: some View {
        if model.isGeocoding {
            HStack(spacing: 8) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(0.9)
                Text(L10n.community_location_loading)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(AppTheme.colors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        } else if let selection = model.selection, selection.hasDisplayText {
            HStack(alignment: .top, spacing: 8) {
                AppIcon(systemName: "mappin.and.ellipse", size: 16, tint: AppTheme.colors.brand)
                VStack(alignment: .leading, spacing: 3) {
                    if !selection.name.isEmpty {
                        Text(selection.name)
                            .font(AppTheme.fonts.body.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                    }
                    if !selection.address.isEmpty, selection.address != selection.name {
                        Text(selection.address)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(AppTheme.colors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        } else if let hintKey = model.hintKey {
            hint(LocalizedStringKey(hintKey), isWarning: true)
        } else {
            Text(L10n.community_location_empty)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 搜索结果

    @ViewBuilder
    private var resultsSection: some View {
        if model.isSearching {
            HStack(spacing: 8) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(0.9)
                Spacer(minLength: 0)
            }
        } else if let errorKey = model.searchErrorKey {
            hint(LocalizedStringKey(errorKey), isWarning: true)
        } else if model.didSearch && model.results.isEmpty {
            Text(L10n.community_location_search_empty)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if !model.results.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.results) { result in
                    Button(action: {
                        searchFocused = false
                        model.select(result)
                    }) {
                        HStack(alignment: .top, spacing: 10) {
                            AppIcon(systemName: "mappin", size: 16, tint: AppTheme.colors.textSecondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(displayName(for: result))
                                    .font(AppTheme.fonts.body)
                                    .foregroundColor(AppTheme.colors.textPrimary)
                                    .multilineTextAlignment(.leading)
                                if !result.address.isEmpty,
                                   !result.name.isEmpty,
                                   result.address != result.name {
                                    Text(result.address)
                                        .font(AppTheme.fonts.subtext)
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.colors.surface1)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func displayName(for result: CommunityLocationSearchResult) -> String {
        return result.name.isEmpty ? result.address : result.name
    }

    private func hint(_ message: LocalizedStringKey, isWarning: Bool) -> some View {
        Text(message)
            .font(AppTheme.fonts.subtext)
            .foregroundColor(isWarning ? AppTheme.colors.warning : AppTheme.colors.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(AppTheme.colors.surface1)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
    }

    // MARK: - 确认栏

    private var canConfirm: Bool {
        guard !model.isGeocoding else { return false }
        return model.confirmSelection() != nil
    }

    private var confirmBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppTheme.colors.border)
                .frame(height: 1)

            Button(action: confirm) {
                Text(L10n.community_location_confirm)
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.onBrand)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(AppTheme.colors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!canConfirm)
            .opacity(canConfirm ? 1 : 0.45)
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 10)
        }
        .background(AppTheme.colors.surface1)
    }

    private func confirm() {
        guard let location = model.confirmSelection() else { return }
        onConfirm(location)
        dismiss()
    }
}

// MARK: - Model

/// 选点页状态编排（系统能力封装：搜索 / 逆地理 / 定位权限）。
final class CommunityLocationPickerModel: NSObject, ObservableObject {

    @Published private(set) var results: [CommunityLocationSearchResult] = []
    @Published private(set) var isSearching = false
    @Published private(set) var searchErrorKey: String?
    @Published private(set) var didSearch = false
    @Published private(set) var selection: CommunityPostLocation?
    @Published private(set) var isGeocoding = false
    @Published private(set) var hintKey: String?
    @Published private(set) var isLocating = false
    @Published private(set) var cameraCenter: CLLocationCoordinate2D = CommunityLocationPickerSupport.defaultCenter
    @Published private(set) var cameraToken = 0

    private let locationManager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var search: MKLocalSearch?
    private var reverseGeocodeWorkItem: DispatchWorkItem?
    private var reverseGeocodeToken = 0
    private var pendingCurrentLocationRequest = false
    private var didConfigure = false
    private var didAutoLocate = false

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    /// 编辑模式预填：有合法坐标时回显并提供地图中心
    func configure(initialLocation: CommunityPostLocation?) {
        guard !didConfigure else { return }
        didConfigure = true
        guard let initial = initialLocation?.normalized,
              initial.hasValidCoordinate,
              let latitude = initial.latitude,
              let longitude = initial.longitude else { return }
        selection = CommunityLocationPickerSupport.makeSelection(name: initial.name,
                                                               address: initial.address,
                                                               latitude: latitude,
                                                               longitude: longitude)
        cameraCenter = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        cameraToken += 1
    }

    /// 进入选点页自动展示手机附近位置：无初始选中位置时按权限决策自动定位
    func autoLocateIfNeeded() {
        guard !didAutoLocate else { return }
        didAutoLocate = true
        let permission = CommunityLocationPermission.from(locationManager.authorizationStatus)
        let action = CommunityLocationPickerSupport.autoLocateAction(
            locationServicesEnabled: CLLocationManager.locationServicesEnabled(),
            permission: permission,
            hasSelection: selection != nil
        )
        switch action {
        case .none:
            break
        case .requestAuthorization:
            pendingCurrentLocationRequest = true
            locationManager.requestWhenInUseAuthorization()
        case .startLocating:
            startLocating()
        case let .showHint(key):
            hintKey = key
        }
    }

    // MARK: 关键词搜索

    func search(query: String) {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        search?.cancel()
        searchErrorKey = nil
        guard !keyword.isEmpty else {
            clearSearch()
            return
        }
        didSearch = true
        isSearching = true
        results = []

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = keyword
        request.region = MKCoordinateRegion(center: cameraCenter,
                                            latitudinalMeters: 20000,
                                            longitudinalMeters: 20000)
        let localSearch = MKLocalSearch(request: request)
        search = localSearch
        localSearch.start { [weak self] response, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isSearching = false
                if let error = error {
                    self.results = []
                    if let mkError = error as? MKError, mkError.code == .placemarkNotFound {
                        self.searchErrorKey = nil
                    } else {
                        self.searchErrorKey = "community_location_search_failed"
                    }
                    return
                }
                let items = response?.mapItems ?? []
                self.results = items.compactMap(Self.searchResult(from:))
                self.searchErrorKey = nil
            }
        }
    }

    func clearSearch() {
        search?.cancel()
        results = []
        searchErrorKey = nil
        isSearching = false
        didSearch = false
    }

    private static func searchResult(from mapItem: MKMapItem) -> CommunityLocationSearchResult? {
        let placemark = mapItem.placemark
        let itemName = mapItem.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let placemarkName = placemark.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = itemName.isEmpty ? placemarkName : itemName
        var address = CommunityLocationPickerSupport.composedAddress(parts: [
            placemark.administrativeArea,
            placemark.locality,
            placemark.subLocality,
            placemark.thoroughfare,
            placemark.subThoroughfare
        ])
        if address.isEmpty {
            address = placemarkName
        }
        let coordinate = placemark.coordinate
        return CommunityLocationPickerSupport.makeSearchResult(name: name,
                                                               address: address,
                                                               latitude: coordinate.latitude,
                                                               longitude: coordinate.longitude)
    }

    func select(_ result: CommunityLocationSearchResult) {
        guard let location = CommunityLocationPickerSupport.makeLocation(name: result.name,
                                                                        address: result.address,
                                                                        latitude: result.latitude,
                                                                        longitude: result.longitude) else {
            return
        }
        selection = location
        hintKey = nil
        cameraCenter = result.coordinate
        cameraToken += 1
    }

    // MARK: 地图拖动选点

    func mapCenterChanged(latitude: Double, longitude: Double) {
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard CLLocationCoordinate2DIsValid(coordinate),
              latitude.isFinite,
              longitude.isFinite else { return }
        // 选中搜索结果后程序化移动地图已被 Map 视图抑制，这里只处理用户拖动
        scheduleReverseGeocode(latitude: latitude, longitude: longitude)
    }

    private func scheduleReverseGeocode(latitude: Double, longitude: Double) {
        reverseGeocodeWorkItem?.cancel()
        reverseGeocodeToken += 1
        let token = reverseGeocodeToken
        geocoder.cancelGeocode()
        isGeocoding = true
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, token == self.reverseGeocodeToken else { return }
            self.reverseGeocode(latitude: latitude, longitude: longitude, token: token)
        }
        reverseGeocodeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func reverseGeocode(latitude: Double, longitude: Double, token: Int) {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            DispatchQueue.main.async {
                guard let self = self, token == self.reverseGeocodeToken else { return }
                self.isGeocoding = false
                guard error == nil, let placemark = placemarks?.first else {
                    self.selection = nil
                    self.hintKey = "community_location_geocode_failed"
                    return
                }
                let placemarkName = placemark.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let address = CommunityLocationPickerSupport.composedAddress(parts: [
                    placemark.administrativeArea,
                    placemark.locality,
                    placemark.subLocality,
                    placemark.thoroughfare,
                    placemark.subThoroughfare
                ])
                let name = placemarkName.isEmpty ? address : placemarkName
                let finalAddress = address.isEmpty ? placemarkName : address
                guard let selected = CommunityLocationPickerSupport.makeSelection(name: name,
                                                                                  address: finalAddress,
                                                                                  latitude: latitude,
                                                                                  longitude: longitude) else {
                    self.selection = nil
                    self.hintKey = "community_location_geocode_failed"
                    return
                }
                self.selection = selected
                self.hintKey = nil
            }
        }
    }

    // MARK: 当前位置（未授权不崩溃，可纯搜索选点）

    func requestCurrentLocation() {
        guard CLLocationManager.locationServicesEnabled() else {
            hintKey = "community_location_unavailable"
            return
        }
        let permission = CommunityLocationPermission.from(locationManager.authorizationStatus)
        switch permission {
        case .notDetermined:
            pendingCurrentLocationRequest = true
            locationManager.requestWhenInUseAuthorization()
        case .authorized:
            startLocating()
        case .denied, .restricted, .unavailable:
            hintKey = permission.messageKey ?? "community_location_unavailable"
        }
    }

    private func startLocating() {
        pendingCurrentLocationRequest = false
        isLocating = true
        hintKey = nil
        locationManager.requestLocation()
    }

    // MARK: 确认

    func confirmSelection() -> CommunityPostLocation? {
        guard let selection = selection,
              selection.hasDisplayText,
              selection.hasValidCoordinate else { return nil }
        return selection
    }
}

// MARK: - CLLocationManagerDelegate

extension CommunityLocationPickerModel: CLLocationManagerDelegate {

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let permission = CommunityLocationPermission.from(manager.authorizationStatus)
        switch permission {
        case .authorized:
            if pendingCurrentLocationRequest {
                startLocating()
            }
        case .denied, .restricted:
            pendingCurrentLocationRequest = false
            isLocating = false
            hintKey = permission.messageKey
        case .notDetermined, .unavailable:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else {
            isLocating = false
            return
        }
        isLocating = false
        let coordinate = last.coordinate
        guard CLLocationCoordinate2DIsValid(coordinate) else {
            hintKey = "community_location_unavailable"
            return
        }
        cameraCenter = coordinate
        cameraToken += 1
        reverseGeocodeWorkItem?.cancel()
        reverseGeocodeToken += 1
        let token = reverseGeocodeToken
        geocoder.cancelGeocode()
        isGeocoding = true
        reverseGeocode(latitude: coordinate.latitude, longitude: coordinate.longitude, token: token)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLocating = false
        hintKey = "community_location_unavailable"
    }
}

// MARK: - MKMapView 包装

/// 地图视图：拖动取中心坐标（程序化回中不触发逆地理）。
private struct CommunityLocationMapView: UIViewRepresentable {

    let center: CLLocationCoordinate2D
    let centerToken: Int
    let onUserCenterChange: (CLLocationCoordinate2D) -> Void

    func makeCoordinator() -> Coordinator {
        return Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.showsUserLocation = true
        mapView.pointOfInterestFilter = .includingAll
        context.coordinator.onUserCenterChange = onUserCenterChange
        context.coordinator.apply(center: center, token: centerToken, on: mapView)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.onUserCenterChange = onUserCenterChange
        context.coordinator.apply(center: center, token: centerToken, on: mapView)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var onUserCenterChange: ((CLLocationCoordinate2D) -> Void)?
        private var lastToken = Int.min
        private var programmaticCenter: CLLocationCoordinate2D?

        func apply(center: CLLocationCoordinate2D, token: Int, on mapView: MKMapView) {
            guard token != lastToken else { return }
            lastToken = token
            programmaticCenter = center
            let region = MKCoordinateRegion(center: center,
                                            latitudinalMeters: 12000,
                                            longitudinalMeters: 12000)
            mapView.setRegion(region, animated: false)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            if let target = programmaticCenter {
                programmaticCenter = nil
                let distance = CLLocation(latitude: mapView.centerCoordinate.latitude,
                                          longitude: mapView.centerCoordinate.longitude)
                    .distance(from: CLLocation(latitude: target.latitude, longitude: target.longitude))
                if distance < 30 {
                    return
                }
            }
            onUserCenterChange?(mapView.centerCoordinate)
        }
    }
}
