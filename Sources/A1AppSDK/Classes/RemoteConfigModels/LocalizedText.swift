//
//  LocalizedText.swift
//  A1AppSDK
//
//  Remote Config copy given as one string or per language.
//

import Foundation

/// Remote copy given either as one string (`"Update now"`) or per language
/// (`{"en": "Update now", "es": "Actualiza ahora"}`).
public struct LocalizedText: Codable, Equatable {
    /// Language code (as written in the payload) → text. A plain string is stored under `""`.
    public let values: [String: String]

    public init(_ text: String) { values = ["": text] }
    public init(_ values: [String: String]) { self.values = values }

    /// A flat Remote Config string: a JSON object is read as a language map, anything else
    /// as plain text. Returns nil for empty input.
    public init?(rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let map = try? JSONDecoder().decode([String: String].self, from: data) {
            self.init(map)
        } else {
            self.init(trimmed)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            values = ["": text]
        } else {
            values = try container.decode([String: String].self)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if values.count == 1, let text = values[""] {
            try container.encode(text)
        } else {
            try container.encode(values)
        }
    }

    /// The text for the app's language: the preferred localization, then its base language
    /// (`pt-BR` → `pt`), then `en`, then any non-empty value. nil when every value is empty.
    public func resolved(preferredLocalizations: [String] = Bundle.main.preferredLocalizations) -> String? {
        var byKey: [String: String] = [:]
        for (key, text) in values {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            byKey[Self.normalize(key)] = text
        }
        guard !byKey.isEmpty else { return nil }
        if let plain = byKey[""] { return plain }

        var candidates: [String] = []
        if let preferred = preferredLocalizations.first.map(Self.normalize), !preferred.isEmpty {
            candidates.append(preferred)
            if let base = preferred.split(separator: "-").first.map(String.init), base != preferred {
                candidates.append(base)
            }
        }
        candidates.append("en")
        for key in candidates {
            if let text = byKey[key] { return text }
        }
        // Any value, picked deterministically.
        return byKey.keys.sorted().first.flatMap { byKey[$0] }
    }

    /// `pt_BR`, `PT-br` → `pt-br`.
    private static func normalize(_ code: String) -> String {
        code.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "-").lowercased()
    }
}
