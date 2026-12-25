import AppKit
import Foundation

public struct HourlyBotSpec: Identifiable, Sendable {
    public let hour: Int
    public let emoji: String
    public let name: String
    public let styleLabel: String
    public let auraSkin: WeatherSkin

    public var id: Int { hour }
    public var resourceName: String { String(format: "bot_%02d", hour) }
    public var menuTitle: String {
        "\(emoji) \(name)（\(styleLabel)）"
    }
}

public enum HourlyBotMode: Equatable, Sendable {
    case auto
    case fixed(Int)

    public var rawValue: String {
        switch self {
        case .auto:
            return "auto"
        case .fixed(let h):
            return "hour_\(h)"
        }
    }

    public init(rawValue: String) {
        if rawValue.hasPrefix("hour_"),
           let h = Int(rawValue.dropFirst(5)),
           HourlyBotCatalog.spec(for: h) != nil {
            self = .fixed(h)
        } else {
            // Any removed legacy mode ("classic", "hour_0".."hour_4") safely migrates to auto rotation.
            self = .auto
        }
    }
}

public enum HourlyBotCatalog {
    public static let defaultSlot: Int = 9
    /// Switch randomly every 10 minutes (600 seconds) across all 3 3D styles.
    public static let rotationIntervalSeconds: Double = 600.0

    public static let all: [HourlyBotSpec] = [
        HourlyBotSpec(hour: 9,  emoji: "☀️", name: "晨光胶囊机", styleLabel: "白瓷暖金", auraSkin: .sunny),
        HourlyBotSpec(hour: 13, emoji: "❄️", name: "薄荷机甲猫", styleLabel: "透壳银铝", auraSkin: .snowy),
        HourlyBotSpec(hour: 17, emoji: "⚡", name: "夜航悬浮球", styleLabel: "暗钛光环", auraSkin: .stormy)
    ]

    public static func spec(for hour: Int) -> HourlyBotSpec? {
        all.first(where: { $0.hour == hour })
    }

    /// Picks a random ready style from all 3, excluding `current` so every 10-minute switch visibly changes.
    public static func randomReadySlot(excluding current: Int? = nil) -> Int {
        let ready = all.map(\.hour).filter { hasSprite(for: $0) }
        guard !ready.isEmpty else { return defaultSlot }
        let candidates = ready.filter { $0 != current }
        return (candidates.isEmpty ? ready : candidates).randomElement() ?? defaultSlot
    }

    public static func imageURL(for hour: Int) -> URL? {
        guard spec(for: hour) != nil else { return nil }
        let filename = String(format: "bot_%02d", hour)
        if let url = Bundle.main.url(forResource: filename, withExtension: "png", subdirectory: "hourly_bots"),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        let devPath = FileManager.default.currentDirectoryPath + "/Resources/hourly_bots/\(filename).png"
        if FileManager.default.fileExists(atPath: devPath) {
            return URL(fileURLWithPath: devPath)
        }
        return nil
    }

    public static func hasSprite(for hour: Int) -> Bool {
        imageURL(for: hour) != nil
    }

    /// Loads ONLY the requested 3D bot PNG from disk.
    public static func loadSprite(for hour: Int) -> NSImage? {
        guard let url = imageURL(for: hour) else { return nil }
        return NSImage(contentsOf: url)
    }
}
