//
//  AddressEditView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

/// 收货地址编辑（新增 / 修改）。省 / 市复用本地两级常量，区 / 县与详细地址为文本输入。
struct AddressEditView: View {
    let address: MallAddressViewState?
    /// 保存回调：传请求体与结果回调（成功由父视图关闭编辑页）
    var onSave: (MallAddressRequest, @escaping (Bool) -> Void) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: MallAddressDraft
    @State private var showRegionPicker = false
    @State private var validationKey: String?
    @State private var saving = false

    init(address: MallAddressViewState?,
         onSave: @escaping (MallAddressRequest, @escaping (Bool) -> Void) -> Void) {
        self.address = address
        self.onSave = onSave
        _draft = State(initialValue: address.map(MallAddressDraft.init(address:)) ?? MallAddressDraft())
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(title: address == nil
                            ? NSLocalizedString("mall_address_new", comment: "")
                            : NSLocalizedString("mall_address_edit", comment: ""))
            ScrollView {
                VStack(spacing: 12) {
                    field(titleKey: "mall_address_receiver", text: $draft.receiverName)
                    field(titleKey: "mall_address_phone", text: $draft.phone, keyboard: .phonePad)

                    Button {
                        showRegionPicker = true
                    } label: {
                        HStack {
                            Text(LocalizedStringKey("mall_address_region"))
                                .font(AppTheme.fonts.body)
                                .foregroundColor(AppTheme.colors.fontSecondary)
                            Spacer()
                            Text(draft.province.isEmpty || draft.city.isEmpty
                                 ? NSLocalizedString("mall_address_select_region", comment: "")
                                 : "\(draft.province) \(draft.city)")
                                .font(AppTheme.fonts.body)
                                .foregroundColor(draft.province.isEmpty ? AppTheme.colors.fontTertiary : AppTheme.colors.fontPrimary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.colors.fontTertiary)
                        }
                        .padding(12)
                        .background(AppTheme.colors.cardBackground)
                        .cornerRadius(AppTheme.layout.radiusMedium)
                    }
                    .buttonStyle(.plain)

                    field(titleKey: "mall_address_district", text: $draft.district)
                    field(titleKey: "mall_address_detail", text: $draft.detailAddress)
                    field(titleKey: "mall_address_tag", text: $draft.tag)

                    Toggle(isOn: $draft.isDefault) {
                        Text(LocalizedStringKey("mall_address_default_toggle"))
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.fontPrimary)
                    }
                    .tint(AppTheme.colors.brandMain)
                    .padding(12)
                    .background(AppTheme.colors.cardBackground)
                    .cornerRadius(AppTheme.layout.radiusMedium)

                    if let key = validationKey {
                        Text(LocalizedStringKey(key))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(Color(hex: "#EF4444"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Spacer().frame(height: 12)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)

            MallPrimaryButton(titleKey: saving ? "mall_saving" : "mall_save", enabled: !saving) {
                save()
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.bottom, 12)
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；被推入导航栈时不隐藏系统导航栏会叠出两个返回按钮
        .navigationBarHidden(true)
        .sheet(isPresented: $showRegionPicker) {
            MallRegionPicker(province: draft.province, city: draft.city) { province, city in
                draft.province = province
                draft.city = city
                showRegionPicker = false
            }
        }
    }

    private func save() {
        if let key = draft.validationKey {
            validationKey = key
            return
        }
        validationKey = nil
        saving = true
        onSave(draft.makeRequest()) { success in
            saving = false
            if success {
                dismiss()
            }
        }
    }

    private func field(titleKey: String,
                       text: Binding<String>,
                       keyboard: UIKeyboardType = .default) -> some View {
        HStack(spacing: 12) {
            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.fontSecondary)
            TextField("", text: text)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.fontPrimary)
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
        }
        .padding(12)
        .background(AppTheme.colors.cardBackground)
        .cornerRadius(AppTheme.layout.radiusMedium)
    }
}

/// 省 / 市两级选择（复用本地 `Provinces` / `Cities` 常量；区县由编辑页文本输入）
struct MallRegionPicker: View {
    let province: String
    let city: String
    var onSelect: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var stage: Stage = .province
    @State private var selectedProvinceCode: String?

    private enum Stage { case province, city }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    if stage == .city {
                        stage = .province
                        selectedProvinceCode = nil
                    } else {
                        dismiss()
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .foregroundColor(AppTheme.colors.fontPrimary)
                }
                .buttonStyle(.plain)
                Spacer()
                Text(LocalizedStringKey(stage == .province ? "mall_address_province" : "mall_address_city"))
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.fontPrimary)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text(LocalizedStringKey("mall_cancel"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.fontSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 12)

            List {
                if stage == .province {
                    ForEach(Provinces.sorted(by: { $0.key < $1.key }), id: \.key) { item in
                        row(title: item.value) {
                            selectedProvinceCode = item.key
                            stage = .city
                        }
                    }
                } else if let code = selectedProvinceCode {
                    let cities = Cities.sorted(by: { $0.key < $1.key }).filter { $0.key.hasPrefix(code) }
                    if cities.isEmpty {
                        row(title: NSLocalizedString("mall_address_city", comment: "")) {
                            if let name = Provinces[code] {
                                onSelect(name, name)
                            }
                        }
                    } else {
                        ForEach(cities, id: \.key) { item in
                            row(title: item.value) {
                                let provinceName = Provinces[code] ?? ""
                                onSelect(provinceName, item.value)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background(AppTheme.colors.background)
    }

    private func row(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.fontPrimary)
                Spacer()
                if title == city || title == province {
                    Image(systemName: "checkmark")
                        .foregroundColor(AppTheme.colors.brandMain)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(AppTheme.colors.background)
    }
}
