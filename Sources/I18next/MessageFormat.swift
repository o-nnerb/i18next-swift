// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

/// A message syntax of its own in place of i18next's `{{value}}` interpolation: i18next's `i18nFormat` plugins, such
/// as `i18next-icu`. See the `I18nextICU` product for ICU MessageFormat.
///
/// With ``I18next/Options/messageFormat`` set:
///
/// - Every text found (or the default value, or the key when there is neither) goes to
///   ``format(_:_:)`` instead of being interpolated. `{{value}}`, `$t(…)` and `skipInterpolation` have no effect.
/// - Keys are looked up exactly as written: no plural (`key_one`) or context (`key_male`) suffixes. The message
///   chooses the form itself.
/// - Objects and arrays are handed back as stored: `returnObjects`, `joinArrays` and `returnedObjectHandler` don't
///   apply.
/// - Post-processors still run on the result.
public protocol MessageFormat: Sendable {
    /// The text to show for `message`. There is no way to fail: a message that can't be formatted should be returned
    /// as it is, or replaced by the implementation's own fallback.
    func format(_ message: String, _ context: I18next.MessageContext) -> String
}

extension I18next {
    /// What a ``MessageFormat`` is told about the message it is handed.
    public struct MessageContext: Sendable {
        /// The key the message was found under (or the last one asked for).
        public var key: String
        public var namespace: String?
        /// The language to format for: the call's `lng`, the active language, or the one the key was found in.
        public var language: String?
        /// `interpolation.defaultVariables`, overridden by the call's variables, `count` and `context`.
        public var values: [String: JSONValue]
        /// The call's options.
        public var options: TranslationOptions

        public init(
            key: String,
            namespace: String? = nil,
            language: String? = nil,
            values: [String: JSONValue] = [:],
            options: TranslationOptions = TranslationOptions()
        ) {
            self.key = key
            self.namespace = namespace
            self.language = language
            self.values = values
            self.options = options
        }
    }
}
