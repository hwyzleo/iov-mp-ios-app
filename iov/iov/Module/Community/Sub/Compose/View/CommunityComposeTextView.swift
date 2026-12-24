//
//  CommunityComposeTextView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import SwiftUI
import UIKit

/// 正文输入框（`UIViewRepresentable` 包装 `UITextView`，IOS-APP-DSN-CR-040 §48.5）。
///
/// 暴露 `selectedRange` 对应的 `cursorOffset`（UTF-16 偏移），选题后由 Intent 在光标处插入 `#话题名#`，
/// 并把新正文与新光标回写；外部光标变化时同步 `selectedRange`，不破坏输入法标记文本（markedText）。
struct CommunityComposeTextView: UIViewRepresentable {

    @Binding var text: String
    @Binding var cursorOffset: Int
    @Binding var isFocused: Bool

    var textColor: UIColor
    var tintColor: UIColor
    var font: UIFont = .systemFont(ofSize: 15)

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.isScrollEnabled = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.textContainerInset = UIEdgeInsets(top: 6, left: 8, bottom: 6, right: 8)
        textView.textContainer.lineFragmentPadding = 0
        textView.autocorrectionType = .default
        textView.textColor = textColor
        textView.tintColor = tintColor
        textView.font = font
        textView.text = text
        textView.selectedRange = clampedRange(location: cursorOffset, text: text)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        textView.textColor = textColor
        textView.tintColor = tintColor
        textView.font = font

        let textChanged = textView.text != text
        if textChanged {
            textView.text = text
        }
        // 外部回写（选题插入）或光标变化时同步选区；用户有选区时 location 相同不折叠选区
        let target = clampedRange(location: cursorOffset, text: text)
        if textChanged || textView.selectedRange.location != target.location {
            textView.selectedRange = target
        }
        if isFocused, !textView.isFirstResponder {
            textView.becomeFirstResponder()
        } else if !isFocused, textView.isFirstResponder {
            textView.resignFirstResponder()
        }
    }

    private func clampedRange(location: Int, text: String) -> NSRange {
        let maxLength = (text as NSString).length
        let clamped = max(0, min(location, maxLength))
        return NSRange(location: clamped, length: 0)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CommunityComposeTextView

        init(_ parent: CommunityComposeTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            if parent.text != textView.text {
                parent.text = textView.text
            }
            let location = textView.selectedRange.location
            if parent.cursorOffset != location {
                parent.cursorOffset = location
            }
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard textView.markedTextRange == nil else { return }
            let location = textView.selectedRange.location
            if parent.cursorOffset != location {
                parent.cursorOffset = location
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused {
                parent.isFocused = true
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.isFocused {
                parent.isFocused = false
            }
        }
    }
}
