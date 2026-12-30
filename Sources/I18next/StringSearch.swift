// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

// The stdlib's `firstRange(of:)`, `split(separator: String)` and `replacing(_:with:)` (`_StringProcessing`)
// require macOS 13 / iOS 16. These are the subset the library needs, available on the package minimums.
//
// Text is matched scalar by scalar, as JavaScript matches code units. Comparing `Character`s would miss a delimiter
// (or a `<`) that a combining mark or a joiner follows, since both then make one grapheme cluster.

extension StringProtocol {
    /// Range of the first occurrence of `needle`, or nil. An empty needle never matches.
    package func indexRange(of needle: String) -> Range<String.Index>? {
        let text = unicodeScalars
        let target = needle.unicodeScalars
        guard !target.isEmpty else { return nil }

        var start = text.startIndex
        while start != text.endIndex {
            var cursor = start
            var matched = target.startIndex
            while matched != target.endIndex, cursor != text.endIndex, text[cursor] == target[matched] {
                text.formIndex(after: &cursor)
                target.formIndex(after: &matched)
            }
            if matched == target.endIndex { return start..<cursor }
            text.formIndex(after: &start)
        }
        return nil
    }

    package func starts(withScalarsOf prefix: String) -> Bool {
        unicodeScalars.starts(with: prefix.unicodeScalars)
    }

    /// `& < > " '` as HTML entities. (i18next 27 no longer escapes `/`.)
    package func escapingHTML() -> String {
        var result = String.UnicodeScalarView()
        result.reserveCapacity(unicodeScalars.count)
        for scalar in unicodeScalars {
            switch scalar {
            case "&": result.append(contentsOf: "&amp;".unicodeScalars)
            case "<": result.append(contentsOf: "&lt;".unicodeScalars)
            case ">": result.append(contentsOf: "&gt;".unicodeScalars)
            case "\"": result.append(contentsOf: "&quot;".unicodeScalars)
            case "'": result.append(contentsOf: "&#39;".unicodeScalars)
            default: result.append(scalar)
            }
        }
        return String(result)
    }

    /// Splits on every occurrence of `separator`, keeping empty pieces.
    package func splitKeepingEmpty(on separator: String) -> [String] {
        let text = Substring(self)
        guard !separator.isEmpty else { return [String(text)] }

        var pieces: [String] = []
        var rest = text
        while let range = rest.indexRange(of: separator) {
            pieces.append(String(rest[..<range.lowerBound]))
            rest = rest[range.upperBound...]
        }
        pieces.append(String(rest))
        return pieces
    }
}
