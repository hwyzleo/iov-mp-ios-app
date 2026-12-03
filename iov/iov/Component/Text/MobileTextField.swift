//
//  MobileTextField.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
import UIKit

/// 手机文本框
///
/// 由 `UITextField` 承接输入：格式化、非法字符过滤与位数截断都在
/// `shouldChangeCharactersIn` 内同步完成并恢复光标位置，
/// 模型回写仅作单向通知，不会反过来改写输入框内容（否则会出现
/// 光标跳到末尾、连续输入被异步回写“吃掉”的问题）。
struct MobileTextField: View {

    @Binding var mobile: String

    var body: some View {
        MobileNumberField(mobile: $mobile)
            .frame(maxWidth: .infinity)
            // UIViewRepresentable 无固有高度，必须给固定行高，否则会被父容器拉伸
            .frame(height: 26)
            .modifier(ClearButton(text: $mobile))
    }
}

// MARK: - UIKit 输入框

private struct MobileNumberField: UIViewRepresentable {

    @Binding var mobile: String
    @Environment(\.isEnabled) private var isEnabled

    func makeUIView(context: Context) -> UITextField {
        let textField = UITextField()
        textField.delegate = context.coordinator
        textField.keyboardType = .numberPad
        textField.textContentType = .telephoneNumber
        textField.autocorrectionType = .no
        textField.autocapitalizationType = .none
        textField.spellCheckingType = .no
        textField.font = .systemFont(ofSize: 18)
        textField.textColor = UIColor(AppTheme.colors.fontPrimary)
        textField.tintColor = UIColor(AppTheme.colors.brandMain)
        textField.attributedPlaceholder = NSAttributedString(
            string: NSLocalizedString("input_mobile", comment: ""),
            attributes: [.foregroundColor: UIColor(AppTheme.colors.fontSecondary).withAlphaComponent(0.6)]
        )
        textField.text = MobileNumber.formatted(mobile)
        textField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return textField
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.parent = self
        uiView.isEnabled = isEnabled
        // 仅在外部值确实变化时回写（如清空按钮），避免覆盖用户输入与光标
        let formatted = MobileNumber.formatted(mobile)
        if uiView.text != formatted {
            uiView.text = formatted
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {

        var parent: MobileNumberField

        init(parent: MobileNumberField) {
            self.parent = parent
        }

        func textField(_ textField: UITextField,
                       shouldChangeCharactersIn range: NSRange,
                       replacementString string: String) -> Bool {
            let current = textField.text ?? ""
            guard let editedRange = Range(range, in: current) else { return false }

            let isDeletion = string.isEmpty
            // 仅接受 ASCII 数字（数字键盘以外的粘贴内容一律忽略）
            let inputDigits = string.filter { $0.isASCII && $0.isNumber }
            if !isDeletion && inputDigits.isEmpty {
                return false
            }

            var workingRange = editedRange
            // 退格落在分隔空格上：连带删除空格前的数字，否则会“按了没反应”
            if isDeletion,
               !editedRange.isEmpty,
               !current[editedRange].contains(where: { $0.isNumber }),
               workingRange.lowerBound > current.startIndex {
                workingRange = current.index(before: workingRange.lowerBound)..<workingRange.upperBound
            }

            let head = current[current.startIndex..<workingRange.lowerBound]
            let replaced = current.replacingCharacters(in: workingRange, with: inputDigits)
            let digits = MobileNumber.limited(replaced)
            let formatted = MobileNumber.formatted(digits)

            // 光标位置：保留“已输入数字个数”，而不是粗暴地放到末尾
            let digitsBeforeCaret = min(MobileNumber.normalized(head + inputDigits).count, digits.count)

            textField.text = formatted
            let caret = MobileNumber.caretIndex(in: formatted, afterDigits: digitsBeforeCaret)
            let caretOffset = formatted.distance(from: formatted.startIndex, to: caret)
            if let position = textField.position(from: textField.beginningOfDocument, offset: caretOffset) {
                textField.selectedTextRange = textField.textRange(from: position, to: position)
            }

            if parent.mobile != formatted {
                parent.mobile = formatted
            }
            return false
        }
    }
}

struct MobileTextField_Previews: PreviewProvider {
    @State static var mobile = ""
    static var previews: some View {
        MobileTextField(mobile: $mobile)
    }
}
