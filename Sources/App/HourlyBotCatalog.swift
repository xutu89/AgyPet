import AppKit
import Foundation

public struct HourlyBotSpec: Identifiable, Sendable {
    public let hour: Int
    public let emoji: String
    public let name: String
    public let styleLabel: String
    public let auraSkin: WeatherSkin
    public let classicSkin: WeatherSkin?

    public var id: Int { hour }
    public var isClassicSeries: Bool { classicSkin != nil }
    public var resourceName: String { String(format: "bot_%02d", hour) }
    public var menuTitle: String {
        "\(emoji) \(name)（\(styleLabel)）"
    }
}

public enum HourlyBotMode: Equatable, Sendable {
    case auto
    case fixed(Int)

    public static var classic: HourlyBotMode { .fixed(HourlyBotCatalog.classicSlot) }

    public var rawValue: String {
        switch self {
        case .auto:
            return "auto"
        case .fixed(let h):
            return h == HourlyBotCatalog.classicSlot ? "classic" : "hour_\(h)"
        }
    }

    public init(rawValue: String) {
        if rawValue == "classic" || rawValue == "hour_0" {
            self = .fixed(HourlyBotCatalog.classicSlot)
        } else if rawValue.hasPrefix("hour_"),
                  let h = Int(rawValue.dropFirst(5)),
                  HourlyBotCatalog.spec(for: h) != nil {
            self = .fixed(h)
        } else {
            self = .auto
        }
    }
}

public enum HourlyBotCatalog {
    public static let classicSlot: Int = 0
    /// Switch randomly every 10 minutes (600 seconds) across all 8 styles.
    public static let rotationIntervalSeconds: Double = 600.0

    public static let all: [HourlyBotSpec] = [
        // 3D 潮玩系列（3 款）
        HourlyBotSpec(hour: 9,  emoji: "☀️", name: "晨光胶囊机", styleLabel: "白瓷暖金",   auraSkin: .sunny,  classicSkin: nil),
        HourlyBotSpec(hour: 13, emoji: "❄️", name: "薄荷机甲猫", styleLabel: "透壳银铝",   auraSkin: .snowy,  classicSkin: nil),
        HourlyBotSpec(hour: 17, emoji: "⚡", name: "夜航悬浮球", styleLabel: "暗钛光环",   auraSkin: .stormy, classicSkin: nil),
        // 经典特工装甲系列（5 款，原天气皮肤完整融入）
        HourlyBotSpec(hour: 0,  emoji: "☁️", name: "原版特工",   styleLabel: "极地陶瓷白", auraSkin: .cloudy, classicSkin: .cloudy),
        HourlyBotSpec(hour: 1,  emoji: "☀️", name: "曜金特工",   styleLabel: "晴空香槟金", auraSkin: .sunny,  classicSkin: .sunny),
        HourlyBotSpec(hour: 2,  emoji: "🌧️", name: "深海特工",   styleLabel: "雨雾冰川蓝", auraSkin: .rainy,  classicSkin: .rainy),
        HourlyBotSpec(hour: 3,  emoji: "❄️", name: "极光特工",   styleLabel: "霜晶极光青", auraSkin: .snowy,  classicSkin: .snowy),
        HourlyBotSpec(hour: 4,  emoji: "⚡", name: "星河特工",   styleLabel: "雷暴星河紫", auraSkin: .stormy, classicSkin: .stormy)
    ]

    public static func spec(for hour: Int) -> HourlyBotSpec? {
        all.first(where: { $0.hour == hour })
    }

    /// Picks a random ready style from all 8, excluding `current` so every 10-minute switch visibly changes.
    public static func randomReadySlot(excluding current: Int? = nil) -> Int {
        let ready = all.map(\.hour).filter { hasSprite(for: $0) }
        guard !ready.isEmpty else { return classicSlot }
        let candidates = ready.filter { $0 != current }
        return (candidates.isEmpty ? ready : candidates).randomElement() ?? classicSlot
    }

    public static func imageURL(for hour: Int) -> URL? {
        if spec(for: hour)?.isClassicSeries == true { return nil }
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
        if spec(for: hour)?.isClassicSeries == true { return true }
        return imageURL(for: hour) != nil
    }

    /// Loads ONLY the requested 3D bot PNG from disk (nil for classic armor series).
    public static func loadSprite(for hour: Int) -> NSImage? {
        if spec(for: hour)?.isClassicSeries == true { return nil }
        guard let url = imageURL(for: hour) else { return nil }
        return NSImage(contentsOf: url)
    }
}
