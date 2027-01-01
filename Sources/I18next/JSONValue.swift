// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

// Apple SDKs ship only the umbrella `Foundation` (built from the same swift-foundation sources);
// every other platform exposes `FoundationEssentials` directly. This is the only file that needs either.
#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// A JSON document node. Translation resources and interpolation variables are expressed with it.
public enum JSONValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])
}

// MARK: - Codable

extension JSONValue: Codable {
    /// Fails on a document nested deeper than 64 objects and arrays: decoding one recurses, and a few hundred levels
    /// would overflow the small stack of a background thread.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            // Asked only of objects and arrays: building `codingPath` for every text would slow a bundle down.
            guard decoder.codingPath.count < Self.maximumDecodingDepth else {
                let reason = "JSON nested deeper than \(Self.maximumDecodingDepth) levels"
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: reason))
            }
            if let value = try? container.decode([JSONValue].self) {
                self = .array(value)
            } else {
                self = .object(try container.decode([String: JSONValue].self))
            }
        }
    }

    private static let maximumDecodingDepth = 64

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public init(json: String) throws {
        self = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
    }

    public init(data: Data) throws {
        self = try JSONDecoder().decode(JSONValue.self, from: data)
    }
}

// MARK: - Literals

extension JSONValue: ExpressibleByNilLiteral {
    public init(nilLiteral: ()) { self = .null }
}

extension JSONValue: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) { self = .bool(value) }
}

extension JSONValue: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
}

extension JSONValue: ExpressibleByFloatLiteral {
    public init(floatLiteral value: Double) { self = .number(value) }
}

extension JSONValue: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
}

extension JSONValue: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
}

extension JSONValue: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}

// MARK: - Accessors

extension JSONValue {
    /// The string, or `nil` when the value is of another kind.
    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    /// The object, or `nil` when the value is of another kind.
    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    /// The value of `key`, or `nil` when this is not an object or has no such key.
    public subscript(key: String) -> JSONValue? {
        objectValue?[key]
    }

    /// JavaScript truthiness: not null, `false`, `0` or `""`.
    var isTruthy: Bool {
        switch self {
        case .null: return false
        case .bool(let value): return value
        case .number(let value): return value != 0 && !value.isNaN
        case .string(let value): return !value.isEmpty
        case .array, .object: return true
        }
    }

    var isArray: Bool {
        if case .array = self { return true }
        return false
    }

    /// The entries of an object (sorted by key) or array, named by key or index.
    var containerEntries: [(name: String, value: JSONValue)] {
        switch self {
        case .object(let fields): return fields.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        case .array(let items): return items.enumerated().map { (String($0.offset), $0.element) }
        default: return []
        }
    }

    /// An object or array of the same kind as `self`, built from `entries`.
    func rebuilt(from entries: [(name: String, value: JSONValue)]) -> JSONValue {
        switch self {
        case .array: return .array(entries.map(\.value))
        default: return .object(Dictionary(entries.map { ($0.name, $0.value) }, uniquingKeysWith: { _, last in last }))
        }
    }

    var isContainer: Bool {
        switch self {
        case .array, .object: return true
        default: return false
        }
    }

    /// A string, number or boolean.
    var isScalar: Bool {
        switch self {
        case .bool, .number, .string: return true
        default: return false
        }
    }

    /// Walks `path` through objects (by key) and arrays (by index).
    func value(at path: some Collection<String>) -> JSONValue? {
        // A loop, since a resource can be nested deeper than the stack of a thread has room for.
        var current = self
        for segment in path {
            switch current {
            case .object(let object):
                guard let next = object[segment] else { return nil }
                current = next
            case .array(let array):
                guard let index = Int(segment), array.indices.contains(index) else { return nil }
                current = array[index]
            default:
                return nil
            }
        }
        return current
    }

    /// The deepest level ``setting(_:to:)`` creates: a longer path ends in one key.
    static let maximumDepth = 100

    /// Returns a copy with `value` stored at `path`, creating objects on the way, as i18next's `setPath` does.
    ///
    /// What is already there is kept: a text, `true` or a number other than zero on the way can't hold the rest of the
    /// path, which then becomes one key (`"a.b"`) next to it. An empty text, zero, `false` and `null` give way.
    func setting(_ path: [String], to value: JSONValue) -> JSONValue {
        var root = self
        root.set(path, to: value)
        return root
    }

    /// ``setting(_:to:)`` in place: what nothing else holds is changed without being copied.
    mutating func set(_ path: [String], to value: JSONValue) {
        guard !path.isEmpty else {
            self = value
            return
        }
        if !isContainer { self = .object([:]) }
        // A list at the root that can't take the path is left as it is.
        _ = store(value, at: path[...], depth: 0)
    }

    /// False when `path` can't be stored under this value, which is then unchanged.
    private mutating func store(_ value: JSONValue, at path: ArraySlice<String>, depth: Int) -> Bool {
        guard let head = path.first else { return false }
        let tail = path.dropFirst()

        /// Stores the rest of the path in `child`, or leaves it as it was when it can't hold it.
        func place(in child: inout JSONValue) -> Bool {
            guard depth < Self.maximumDepth else { return false }
            if child.isContainer { return child.store(value, at: tail, depth: depth + 1) }
            guard !child.isTruthy else { return false }
            var fresh = JSONValue.object([:])
            guard fresh.store(value, at: tail, depth: depth + 1) else { return false }
            child = fresh
            return true
        }

        // Everything that changes is left with one owner: `self` is emptied, and a child is taken out of its
        // container. Otherwise every key added to a bundle would copy the whole of it. (A `switch` over `self` would
        // keep the copy alive.)
        if case .object(var object) = self {
            self = .null
            if tail.isEmpty {
                object[head] = value
            } else {
                var child = JSONValue.null
                let slot = object.index(forKey: head)
                if let slot { swap(&child, &object.values[slot]) }
                if place(in: &child) {
                    object[head] = child
                } else {
                    if slot != nil { object[head] = child }
                    object[path.joined(separator: ".")] = value
                }
            }
            self = .object(object)
            return true
        }
        if case .array(var array) = self {
            // A list grows to take an index near its end; anything else becomes a key of the object around it.
            guard let index = Int(head), index >= 0, index <= array.count + 100 else { return false }
            self = .null
            var child = JSONValue.null
            if index < array.count { swap(&child, &array[index]) }
            if tail.isEmpty {
                child = value
            } else if !place(in: &child) {
                if index < array.count { array[index] = child }
                self = .array(array)
                return false
            }
            while array.count <= index { array.append(.null) }
            array[index] = child
            self = .array(array)
            return true
        }
        return false
    }

    /// Recursive merge. Existing leaves are replaced only when `overwrite` is true.
    func deepExtended(with other: JSONValue, overwrite: Bool) -> JSONValue {
        guard case .object(var target) = self, case .object(let source) = other else {
            return overwrite ? other : self
        }
        for (key, value) in source {
            if let existing = target[key] {
                target[key] = existing.deepExtended(with: value, overwrite: overwrite)
            } else {
                target[key] = value
            }
        }
        return .object(target)
    }

    /// Top-level merge where `other` wins.
    func shallowExtended(with other: JSONValue) -> JSONValue {
        guard case .object(var target) = self, case .object(let source) = other else { return other }
        target.merge(source) { _, new in new }
        return .object(target)
    }

    /// What JavaScript's `String(value)` gives, which is what i18next substitutes into a translation: `null` is empty,
    /// arrays are joined with commas, objects are `[object Object]`.
    public var interpolationString: String {
        switch self {
        case .null: return ""
        case .bool(let value): return value ? "true" : "false"
        case .string(let value): return value
        case .number(let value): return Self.javaScriptNumber(value)
        case .array(let items): return items.map(\.interpolationString).joined(separator: ",")
        case .object: return "[object Object]"
        }
    }

    /// `Number.prototype.toString`: plain digits for 1e-6 ..< 1e21, exponent form outside that range.
    static func javaScriptNumber(_ value: Double) -> String {
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
        if value == 0 { return "0" }

        let sign = value < 0 ? "-" : ""
        let magnitude = abs(value)
        if magnitude >= 1e21 || magnitude < 1e-6 {
            let text = "\(magnitude)"  // "1.5e-07", "1e+21"
            guard let marker = text.firstIndex(of: "e") else { return sign + text }
            let exponent = Int(text[text.index(after: marker)...].drop { $0 == "+" }) ?? 0
            return sign + text[..<marker] + "e" + (exponent < 0 ? "-" : "+") + String(abs(exponent))
        }
        let (integer, fraction) = PluralOperands.digits(of: "\(magnitude)")
        return sign + integer + (fraction.isEmpty || fraction == "0" ? "" : "." + fraction)
    }
}
