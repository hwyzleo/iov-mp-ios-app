//
//  AddressPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - Types

enum AddressPageTypes {
    enum Model {
        enum ContentState: Equatable {
            case loading
            case content
            case empty
            case error(MallFailure)
        }
    }
}

// MARK: - State

protocol AddressPageModelStateProtocol {
    var contentState: AddressPageTypes.Model.ContentState { get }
    var addresses: [MallAddressViewState] { get }
    var busy: Bool { get }
    var presentationError: MallFailure? { get }
}

protocol AddressPageModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateAddresses(_ addresses: [MallAddressViewState])
    func setBusy(_ busy: Bool)
    func displayError(_ failure: MallFailure)
    func displayBlockingError(_ failure: MallFailure)
    func clearError()
}

protocol AddressPageIntentProtocol: MviIntentProtocol {
    func viewOnAppear()
    func onRefresh()
    func onDelete(addressId: String)
    func onSetDefault(addressId: String)
    func save(addressId: String?, request: MallAddressRequest, completion: @escaping (Bool) -> Void)
    func onDismissError()
}

// MARK: - Model

final class AddressPageModel: ObservableObject, AddressPageModelStateProtocol, AddressPageModelActionProtocol {
    @Published private(set) var contentState: AddressPageTypes.Model.ContentState = .loading
    @Published private(set) var addresses: [MallAddressViewState] = []
    @Published private(set) var busy = false
    @Published private(set) var presentationError: MallFailure?

    func displayLoading() {
        contentState = .loading
        presentationError = nil
    }

    func updateAddresses(_ addresses: [MallAddressViewState]) {
        self.addresses = addresses
        contentState = addresses.isEmpty ? .empty : .content
    }

    func setBusy(_ busy: Bool) { self.busy = busy }
    func displayError(_ failure: MallFailure) { presentationError = failure }
    func displayError(text: String) { presentationError = .other(code: "", message: text) }
    func displayBlockingError(_ failure: MallFailure) { contentState = .error(failure) }
    func clearError() { presentationError = nil }
}

// MARK: - Intent

final class AddressPageIntent: AddressPageIntentProtocol {
    private weak var model: AddressPageModel?
    private let service: MallServiceProtocol
    private var didLoad = false

    init(model: AddressPageModel, service: MallServiceProtocol = RealMallService()) {
        self.model = model
        self.service = service
    }

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    func onRefresh() {
        load()
    }

    func onDelete(addressId: String) {
        guard model?.busy == false else { return }
        model?.setBusy(true)
        service.deleteAddress(addressId: addressId) { [weak self] result in
            guard let self = self else { return }
            self.model?.setBusy(false)
            switch result {
            case .success:
                self.load()
            case let .failure(failure):
                if failure == .addressNotFound {
                    // 地址已不存在：以服务端为准刷新列表，同时保留可读提示
                    self.load()
                }
                self.model?.displayError(failure)
            }
        }
    }

    func onSetDefault(addressId: String) {
        guard model?.busy == false else { return }
        model?.setBusy(true)
        service.setDefaultAddress(addressId: addressId) { [weak self] result in
            guard let self = self else { return }
            self.model?.setBusy(false)
            switch result {
            case .success:
                self.load()
            case let .failure(failure):
                if failure == .addressConflict || failure == .addressNotFound {
                    self.load()
                }
                self.model?.displayError(failure)
            }
        }
    }

    func save(addressId: String?, request: MallAddressRequest, completion: @escaping (Bool) -> Void) {
        guard model?.busy == false else {
            completion(false)
            return
        }
        model?.setBusy(true)
        let handler: (Result<MallAddress, MallFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.model?.setBusy(false)
            switch result {
            case .success:
                self.load()
                completion(true)
            case let .failure(failure):
                self.model?.displayError(failure)
                completion(false)
            }
        }
        if let addressId = addressId {
            service.updateAddress(addressId: addressId, request: request, completion: handler)
        } else {
            service.createAddress(request, completion: handler)
        }
    }

    func onDismissError() {
        model?.clearError()
    }

    private func load() {
        model?.displayLoading()
        service.addresses { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dtos):
                self.model?.updateAddresses(MallViewStateMapper.addresses(dtos))
            case let .failure(failure):
                self.model?.displayBlockingError(failure)
            }
        }
    }
}

// MARK: - View

struct AddressPage: View {
    @StateObject private var model: AddressPageModel
    private let intent: AddressPageIntentProtocol

    private let onSelect: ((MallAddressViewState) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var showEditor = false
    @State private var editing: MallAddressViewState?

    init(onSelect: ((MallAddressViewState) -> Void)? = nil,
         service: MallServiceProtocol = RealMallService()) {
        let model = AddressPageModel()
        _model = StateObject(wrappedValue: model)
        intent = AddressPageIntent(model: model, service: service)
        self.onSelect = onSelect
    }

    var body: some View {
        VStack(spacing: 0) {
            if onSelect == nil {
                TopBackTitleBar(titleLocal: LocalizedStringKey("mall_addresses"))
            } else {
                TopBackTitleBar(titleLocal: LocalizedStringKey("mall_select_address"))
            }
            content
            if model.contentState != .loading {
                MallPrimaryButton(titleKey: "mall_address_new") {
                    editing = nil
                    showEditor = true
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.bottom, 12)
            }
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；被推入导航栈时不隐藏系统导航栏会叠出两个返回按钮
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .sheet(isPresented: $showEditor) {
            AddressEditView(address: editing) { request, completion in
                intent.save(addressId: editing?.addressId, request: request) { success in
                    completion(success)
                    if success {
                        showEditor = false
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.contentState {
        case .loading:
            Spacer()
            MallLoadingView()
            Spacer()
        case .empty:
            Spacer()
            MallEmptyStateView(textKey: "mall_addresses_empty")
            Spacer()
        case let .error(failure):
            Spacer()
            MallErrorStateView(failure: failure) { intent.onRefresh() }
            Spacer()
        case .content:
            ScrollView {
                VStack(spacing: 12) {
                    if let failure = model.presentationError {
                        MallErrorBanner(failure: failure) { intent.onDismissError() }
                    }
                    ForEach(model.addresses) { address in
                        row(address)
                    }
                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func row(_ address: MallAddressViewState) -> some View {
        Button {
            if let onSelect = onSelect {
                onSelect(address)
                dismiss()
            } else {
                editing = address
                showEditor = true
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(address.receiverName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                    Text(address.phone)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                    Spacer()
                    if address.isDefault {
                        Text(LocalizedStringKey("mall_address_default"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(AppTheme.colors.onBrand)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppTheme.colors.brand)
                            .cornerRadius(AppTheme.layout.radiusHard)
                    }
                    if let tag = address.displayTag {
                        Text(tag)
                            .font(.system(size: 10))
                            .foregroundColor(AppTheme.colors.brand)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .overlay(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHard).stroke(AppTheme.colors.brand.opacity(0.6), lineWidth: 0.5))
                    }
                }
                Text(address.fullAddress)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.leading)
                if onSelect == nil {
                    HStack(spacing: 16) {
                        if !address.isDefault {
                            Button {
                                intent.onSetDefault(addressId: address.addressId)
                            } label: {
                                Text(LocalizedStringKey("mall_address_set_default"))
                                    .font(.system(size: 11))
                                    .foregroundColor(AppTheme.colors.brand)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Button {
                            intent.onDelete(addressId: address.addressId)
                        } label: {
                            Text(LocalizedStringKey("mall_delete"))
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.colors.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(12)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusCard)
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
    }
}

// MARK: - Build

extension AddressPage {
    static func build(onSelect: ((MallAddressViewState) -> Void)? = nil) -> some View {
        AddressPage(onSelect: onSelect)
    }
}
