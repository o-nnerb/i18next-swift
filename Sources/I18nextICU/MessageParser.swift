// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

/// Why an ICU message could not be parsed or formatted.
public struct ICUMessageError: Error, Sendable, Equatable, CustomStringConvertible {
    public let description: String
    init(_ description: String) { self.description = description }
}

/// A piece of a parsed message.
indirect enum MessageNode: Sendable, Equatable {
    case literal(String)
    /// `{name}`
    case argument(String)
    /// `{name, number}`, `{name, date, long}`, `{name, time, ::Hm}`
    case formatted(String, ArgumentKind, style: ArgumentStyle?)
    /// `{name, select, …}`
    case select(String, cases: [String: [MessageNode]])
    /// `{name, plural, …}` and `{name, selectordinal, …}`
    case plural(String, ordinal: Bool, offset: Double, cases: [String: [MessageNode]])
    /// `#` inside a plural arm: the number, less the offset.
    case pound
}

enum ArgumentKind: String, Sendable {
    case number, date, time
}

enum ArgumentStyle: Sendable, Equatable {
    case named(String)
    case skeleton(String)
}

/// ICU MessageFormat as `intl-messageformat` reads it (the parser behind `i18next-icu`), with tags left as text.
struct MessageParser {
    private let scalars: [Unicode.Scalar]
    private var position = 0
    private let requiresOtherClause: Bool

    /// Deeper than any message written by hand; keeps a hostile one from overflowing the stack.
    private static let maximumDepth = 50

    private init(_ message: String, requiresOtherClause: Bool) {
        scalars = Array(message.unicodeScalars)
        self.requiresOtherClause = requiresOtherClause
    }

    static func parse(_ message: String, requiresOtherClause: Bool = true) throws(ICUMessageError) -> [MessageNode] {
        var parser = MessageParser(message, requiresOtherClause: requiresOtherClause)
        return try parser.message(depth: 0, inPlural: false)
    }

    private var current: Unicode.Scalar? { position < scalars.count ? scalars[position] : nil }
    private var following: Unicode.Scalar? { position + 1 < scalars.count ? scalars[position + 1] : nil }

    /// Text and arguments up to the end, or up to the `}` closing the arm being read.
    private mutating func message(depth: Int, inPlural: Bool) throws(ICUMessageError) -> [MessageNode] {
        guard depth <= Self.maximumDepth else { throw ICUMessageError("message is nested too deeply") }

        var nodes: [MessageNode] = []
        var text = String.UnicodeScalarView()
        func flush() {
            if !text.isEmpty { nodes.append(.literal(String(text))) }
            text = String.UnicodeScalarView()
        }

        while let scalar = current {
            if scalar == "{" {
                flush()
                nodes.append(try argument(depth: depth))
            } else if scalar == "}", depth > 0 {
                break
            } else if scalar == "#", inPlural {
                flush()
                nodes.append(.pound)
                position += 1
            } else if scalar == "'" {
                text.append(contentsOf: quoted(inPlural: inPlural))
            } else {
                text.append(scalar)
                position += 1
            }
        }
        flush()
        return nodes
    }

    /// `''` is an apostrophe; an apostrophe before `{`, `}`, `<`, `>` (or `#` in a plural) starts text taken literally,
    /// up to the next lone apostrophe. Any other apostrophe is just itself.
    private mutating func quoted(inPlural: Bool) -> String.UnicodeScalarView {
        var text = String.UnicodeScalarView()
        switch following {
        case "'":
            position += 2
            text.append("'")
            return text
        case "{", "}", "<", ">": break
        case "#" where inPlural: break
        default:
            position += 1
            text.append("'")
            return text
        }

        position += 1
        while let scalar = current {
            position += 1
            if scalar != "'" {
                text.append(scalar)
            } else if current == "'" {
                text.append("'")
                position += 1
            } else {
                break
            }
        }
        return text
    }

    private mutating func argument(depth: Int) throws(ICUMessageError) -> MessageNode {
        position += 1  // {
        skipSpace()
        guard current != nil else { throw ICUMessageError("expected a closing brace") }
        guard current != "}" else { throw ICUMessageError("empty argument") }
        let name = identifier()
        guard !name.isEmpty else { throw ICUMessageError("malformed argument") }
        skipSpace()

        if consume("}") { return .argument(name) }
        guard consume(",") else { throw ICUMessageError("expected , or } after \(name)") }
        skipSpace()
        let type = identifier()
        skipSpace()

        switch type {
        case "number", "date", "time":
            var style: ArgumentStyle?
            if consume(",") {
                skipSpace()
                style = try argumentStyle()
            }
            try expect("}")
            return .formatted(name, ArgumentKind(rawValue: type)!, style: style)
        case "select":
            try expect(",")
            skipSpace()
            let cases = try cases(depth: depth, plural: false, first: identifier())
            try expect("}")
            return .select(name, cases: cases)
        case "plural", "selectordinal":
            try expect(",")
            skipSpace()
            var first = selector(plural: true)
            var offset = 0.0
            if first == "offset" {
                try expect(":")
                skipSpace()
                guard let value = Double(integer()) else { throw ICUMessageError("offset must be an integer") }
                offset = value
                skipSpace()
                first = selector(plural: true)
            }
            let cases = try cases(depth: depth, plural: true, first: first)
            try expect("}")
            return .plural(name, ordinal: type == "selectordinal", offset: offset, cases: cases)
        default:
            throw ICUMessageError("unknown argument type \(type.isEmpty ? "(none)" : type)")
        }
    }

    /// `one {…} other {…}`
    private mutating func cases(
        depth: Int,
        plural: Bool,
        first: String
    ) throws(ICUMessageError) -> [String: [MessageNode]] {
        var cases: [String: [MessageNode]] = [:]
        var key = first
        while !key.isEmpty {
            guard cases[key] == nil else { throw ICUMessageError("\(key) appears twice") }
            skipSpace()
            try expect("{")
            cases[key] = try message(depth: depth + 1, inPlural: plural)
            try expect("}")
            skipSpace()
            key = selector(plural: plural)
        }
        guard !cases.isEmpty else { throw ICUMessageError("expected a case") }
        guard !requiresOtherClause || cases["other"] != nil else { throw ICUMessageError("missing the other case") }
        return cases
    }

    /// A keyword, or `=N` in a plural.
    private mutating func selector(plural: Bool) -> String {
        guard plural, current == "=" else { return identifier() }
        position += 1
        let number = integer()
        return number.isEmpty ? "" : "=" + number
    }

    private mutating func integer() -> String {
        var text = String.UnicodeScalarView()
        if current == "-" || current == "+" {
            if current == "-" { text.append("-") }
            position += 1
        }
        while let scalar = current, "0"..."9" ~= scalar {
            text.append(scalar)
            position += 1
        }
        return String(text)
    }

    /// The rest of `{x, number, …`: everything up to the unmatched `}`, apostrophes hiding braces.
    private mutating func argumentStyle() throws(ICUMessageError) -> ArgumentStyle {
        let start = position
        var open = 0
        while let scalar = current {
            if scalar == "'" {
                position += 1
                while let next = current, next != "'" { position += 1 }
                guard current != nil else { throw ICUMessageError("unclosed quote in a style") }
            } else if scalar == "{" {
                open += 1
            } else if scalar == "}" {
                if open == 0 { break }
                open -= 1
            }
            position += 1
        }

        var end = position
        while end > start, scalars[end - 1].properties.isPatternWhitespace { end -= 1 }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars[start..<end])
        var text = String(view)

        guard !text.isEmpty else { throw ICUMessageError("expected a style") }
        guard text.hasPrefix("::") else { return .named(text) }
        text.removeFirst(2)
        let skeleton = text.drop { $0.unicodeScalars.allSatisfy(\.properties.isPatternWhitespace) }
        guard !skeleton.isEmpty else { throw ICUMessageError("expected a skeleton") }
        return .skeleton(String(skeleton))
    }

    private mutating func identifier() -> String {
        var text = String.UnicodeScalarView()
        while let scalar = current,
            !scalar.properties.isPatternWhitespace, !Self.isSyntax(scalar)
        {
            text.append(scalar)
            position += 1
        }
        return String(text)
    }

    /// Unicode's `Pattern_Syntax`, a set that never changes (UAX #31). `_` is not part of it.
    private static let syntax: [ClosedRange<UInt32>] = [
        0x21...0x2F, 0x3A...0x40, 0x5B...0x5E, 0x60...0x60, 0x7B...0x7E, 0xA1...0xA7, 0xA9...0xA9, 0xAB...0xAC,
        0xAE...0xAE, 0xB0...0xB1, 0xB6...0xB6, 0xBB...0xBB, 0xBF...0xBF, 0xD7...0xD7, 0xF7...0xF7, 0x2010...0x2027,
        0x2030...0x203E, 0x2041...0x2053, 0x2055...0x205E, 0x2190...0x245F, 0x2500...0x2775, 0x2794...0x2BFF,
        0x2E00...0x2E7F, 0x3001...0x3003, 0x3008...0x3020, 0x3030...0x3030, 0xFD3E...0xFD3F, 0xFE45...0xFE46,
    ]

    private static func isSyntax(_ scalar: Unicode.Scalar) -> Bool {
        syntax.contains { $0.contains(scalar.value) }
    }

    private mutating func skipSpace() {
        while current?.properties.isPatternWhitespace == true { position += 1 }
    }

    private mutating func consume(_ scalar: Unicode.Scalar) -> Bool {
        guard current == scalar else { return false }
        position += 1
        return true
    }

    private mutating func expect(_ scalar: Unicode.Scalar) throws(ICUMessageError) {
        guard consume(scalar) else { throw ICUMessageError("expected \(scalar)") }
    }
}
