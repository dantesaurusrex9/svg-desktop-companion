import AppKit

// MARK: - Block model

enum ConversationMarkdownBlock: Equatable {
    case paragraph(String)
    case code(language: String, body: String, isDiff: Bool)
}

// MARK: - Inline span model (for paragraph rendering)

enum ConversationInlineSpan: Equatable {
    case plain(String)
    case code(String)
    case bold(String)
}

// MARK: - Parser

enum ConversationMarkdown {
    /// Parse assistant text into a list of blocks.
    /// An unterminated trailing fence is treated as an open (streaming) code block.
    static func parse(_ text: String) -> [ConversationMarkdownBlock] {
        var blocks: [ConversationMarkdownBlock] = []
        let lines = text.components(separatedBy: "\n")

        var i = 0
        while i < lines.count {
            let line = lines[i]
            if let lang = fenceLanguage(from: line) {
                // Collect code body until closing fence or end of input
                var body: [String] = []
                i += 1
                while i < lines.count {
                    if lines[i].hasPrefix("```") {
                        i += 1
                        break
                    }

                    body.append(lines[i])
                    i += 1
                }

                let bodyText = body.joined(separator: "\n")
                let diff = isDiffContent(language: lang, body: bodyText)
                blocks.append(.code(language: lang, body: bodyText, isDiff: diff))
            } else {
                // Accumulate paragraph lines until next fence or end
                var paraLines: [String] = []
                while i < lines.count && fenceLanguage(from: lines[i]) == nil {
                    paraLines.append(lines[i])
                    i += 1
                }

                let joined = paraLines.joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !joined.isEmpty {
                    blocks.append(.paragraph(joined))
                }
            }
        }

        return blocks
    }

    /// Parse a paragraph string into inline spans for bold and inline code.
    static func parseInline(_ text: String) -> [ConversationInlineSpan] {
        var spans: [ConversationInlineSpan] = []
        var remaining = text[text.startIndex...]

        while !remaining.isEmpty {
            // Look for `code` or **bold**
            let codeRange = remaining.range(of: "`")
            let boldRange = remaining.range(of: "**")

            let firstRange: (Range<String.Index>, Bool)? = switch (codeRange, boldRange) {
            case let (c?, b?):
                c.lowerBound < b.lowerBound ? (c, true) : (b, false)
            case let (c?, nil):
                (c, true)
            case let (nil, b?):
                (b, false)
            case (nil, nil):
                nil
            }

            guard let (markerRange, isCode) = firstRange else {
                if !remaining.isEmpty {
                    spans.append(.plain(String(remaining)))
                }
                break
            }

            // Emit text before the marker
            let before = String(remaining[..<markerRange.lowerBound])
            if !before.isEmpty {
                spans.append(.plain(before))
            }

            if isCode {
                // Find closing backtick
                let afterOpen = remaining[markerRange.upperBound...]
                if let closeRange = afterOpen.range(of: "`") {
                    let inner = String(afterOpen[..<closeRange.lowerBound])
                    spans.append(.code(inner))
                    remaining = afterOpen[closeRange.upperBound...]
                } else {
                    // No closing backtick — treat rest as plain
                    spans.append(.plain(String(remaining[markerRange.lowerBound...])))
                    break
                }
            } else {
                // Find closing **
                let afterOpen = remaining[markerRange.upperBound...]
                if let closeRange = afterOpen.range(of: "**") {
                    let inner = String(afterOpen[..<closeRange.lowerBound])
                    spans.append(.bold(inner))
                    remaining = afterOpen[closeRange.upperBound...]
                } else {
                    spans.append(.plain(String(remaining[markerRange.lowerBound...])))
                    break
                }
            }
        }

        return spans
    }

    // MARK: - Private helpers

    private static func fenceLanguage(from line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .init(charactersIn: " \t"))
        guard trimmed.hasPrefix("```") else {
            return nil
        }

        // Only the opening fence; closing fence returns nil-like (we just check hasPrefix above)
        let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lang.isEmpty ? "code" : lang
    }

    static func isDiffContent(language: String, body: String) -> Bool {
        if language == "diff" || language == "patch" {
            return true
        }

        let lines = body.components(separatedBy: "\n").filter { !$0.isEmpty }
        guard lines.count >= 2 else {
            return false
        }

        let diffLines = lines.filter { line in
            line.hasPrefix("+") || line.hasPrefix("-") || line.hasPrefix("@@")
        }

        return Double(diffLines.count) / Double(lines.count) > 0.35
    }
}

// MARK: - Rendering helpers

enum ConversationMarkdownRenderer {
    static var codeFont: NSFont { NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular) }
    static var inlineCodeFont: NSFont { NSFont.monospacedSystemFont(ofSize: 12, weight: .regular) }

    // Diff line colors
    static var diffAddText: NSColor { NSColor(calibratedRed: 0x7E / 255, green: 0xE7 / 255, blue: 0x87 / 255, alpha: 1) }
    static var diffAddBg: NSColor { NSColor(calibratedRed: 0x2E / 255, green: 0xA0 / 255, blue: 0x43 / 255, alpha: 0.16) }
    static var diffRemText: NSColor { NSColor(calibratedRed: 0xFF / 255, green: 0x7B / 255, blue: 0x72 / 255, alpha: 1) }
    static var diffRemBg: NSColor { NSColor(calibratedRed: 0xF8 / 255, green: 0x51 / 255, blue: 0x49 / 255, alpha: 0.16) }
    static var diffHunkText: NSColor { NSColor(calibratedRed: 0xFC / 255, green: 0xBA / 255, blue: 0x03 / 255, alpha: 1) }
    static var codeText: NSColor { NSColor.white.withAlphaComponent(0.92) }

    static func attributedCodeBody(
        _ body: String,
        isDiff: Bool,
        width: CGFloat
    ) -> NSAttributedString {
        guard isDiff else {
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineBreakMode = .byWordWrapping
            return NSAttributedString(
                string: body,
                attributes: [
                    .font: codeFont,
                    .foregroundColor: codeText,
                    .paragraphStyle: paragraphStyle
                ]
            )
        }

        // Diff: color each line
        let result = NSMutableAttributedString()
        let lines = body.components(separatedBy: "\n")
        for (idx, line) in lines.enumerated() {
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineBreakMode = .byWordWrapping

            var attrs: [NSAttributedString.Key: Any] = [
                .font: codeFont,
                .paragraphStyle: paragraphStyle
            ]

            if line.hasPrefix("+") {
                attrs[.foregroundColor] = diffAddText
                attrs[.backgroundColor] = diffAddBg
            } else if line.hasPrefix("-") {
                attrs[.foregroundColor] = diffRemText
                attrs[.backgroundColor] = diffRemBg
            } else if line.hasPrefix("@@") {
                attrs[.foregroundColor] = diffHunkText
            } else {
                attrs[.foregroundColor] = codeText
            }

            let suffix = idx < lines.count - 1 ? "\n" : ""
            result.append(NSAttributedString(string: line + suffix, attributes: attrs))
        }

        return result
    }

    static func attributedParagraph(
        _ text: String,
        font: NSFont,
        textColor: NSColor
    ) -> NSAttributedString {
        let spans = ConversationMarkdown.parseInline(text)
        let result = NSMutableAttributedString()
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineBreakMode = .byWordWrapping

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.72)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -1)

        for span in spans {
            switch span {
            case .plain(let s):
                result.append(NSAttributedString(
                    string: s,
                    attributes: [
                        .font: font,
                        .foregroundColor: textColor,
                        .paragraphStyle: paragraphStyle,
                        .shadow: shadow
                    ]
                ))
            case .code(let s):
                let amberTint = NSColor(calibratedRed: 0xFC / 255, green: 0xBA / 255, blue: 0x03 / 255, alpha: 0.88)
                result.append(NSAttributedString(
                    string: s,
                    attributes: [
                        .font: inlineCodeFont,
                        .foregroundColor: amberTint,
                        .paragraphStyle: paragraphStyle,
                        .shadow: shadow
                    ]
                ))
            case .bold(let s):
                let boldFont = NSFont.systemFont(ofSize: font.pointSize, weight: .bold)
                result.append(NSAttributedString(
                    string: s,
                    attributes: [
                        .font: boldFont,
                        .foregroundColor: textColor,
                        .paragraphStyle: paragraphStyle,
                        .shadow: shadow
                    ]
                ))
            }
        }

        return result
    }
}
