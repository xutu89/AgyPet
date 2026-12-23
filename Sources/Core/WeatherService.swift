import Foundation

public enum WeatherSkin: String, CaseIterable, Sendable {
    case sunny
    case cloudy
    case rainy
    case snowy
    case stormy

    public var menuTitle: String {
        switch self {
        case .sunny: return "☀️ 晴空香槟金 (晴天)"
        case .cloudy: return "☁️ 极地陶瓷白 (多云)"
        case .rainy: return "🌧️ 雨雾冰川蓝 (雨天)"
        case .snowy: return "❄️ 霜晶极光青 (雪天/严寒)"
        case .stormy: return "⚡ 雷暴星河紫 (雷暴/大风)"
        }
    }

    public var shortName: String {
        switch self {
        case .sunny: return "晴空香槟金"
        case .cloudy: return "极地陶瓷白"
        case .rainy: return "雨雾冰川蓝"
        case .snowy: return "霜晶极光青"
        case .stormy: return "雷暴星河紫"
        }
    }

    public var emoji: String {
        switch self {
        case .sunny: return "☀️"
        case .cloudy: return "☁️"
        case .rainy: return "🌧️"
        case .snowy: return "❄️"
        case .stormy: return "⚡"
        }
    }
}

public enum SkinSelectionMode: Equatable, Sendable {
    case auto
    case fixed(WeatherSkin)

    public var rawValue: String {
        switch self {
        case .auto: return "auto"
        case .fixed(let skin): return skin.rawValue
        }
    }

    public init(rawValue: String) {
        if rawValue == "auto" {
            self = .auto
        } else if let skin = WeatherSkin(rawValue: rawValue) {
            self = .fixed(skin)
        } else {
            self = .auto
        }
    }
}

public struct WeatherSnapshot: Equatable, Sendable {
    public let city: String
    public let temperatureC: Double
    public let weatherCode: Int
    public let conditionText: String
    public let skin: WeatherSkin
    public let updatedAt: Date

    public init(
        city: String,
        temperatureC: Double,
        weatherCode: Int,
        conditionText: String,
        skin: WeatherSkin,
        updatedAt: Date = Date()
    ) {
        self.city = city
        self.temperatureC = temperatureC
        self.weatherCode = weatherCode
        self.conditionText = conditionText
        self.skin = skin
        self.updatedAt = updatedAt
    }

    public static func mapSkin(wmoCode: Int, tempC: Double, windKmh: Double = 0.0) -> (skin: WeatherSkin, condition: String) {
        if wmoCode == 95 || wmoCode == 96 || wmoCode == 99 || windKmh >= 38.0 {
            return (.stormy, wmoCode >= 95 ? "雷阵雨" : "大风")
        }
        if [71, 73, 75, 77, 85, 86].contains(wmoCode) || tempC <= 2.0 {
            return (.snowy, [71, 73, 75, 77, 85, 86].contains(wmoCode) ? "降雪" : "严寒")
        }
        if [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82].contains(wmoCode) {
            return (.rainy, wmoCode < 60 ? "毛毛雨" : "降雨")
        }
        if wmoCode == 0 || wmoCode == 1 {
            return (.sunny, "晴朗")
        }
        if wmoCode == 45 || wmoCode == 48 {
            return (.cloudy, "薄雾")
        }
        return (.cloudy, "多云")
    }

    public var summaryText: String {
        let tempInt = Int(temperatureC.rounded())
        return "\(city) · \(conditionText) \(tempInt)°C"
    }
}

public final class WeatherService: @unchecked Sendable {
    private let defaults = UserDefaults.standard
    private let cachedCityKey = "weatherCachedCity_v1"
    private let cachedLatKey = "weatherCachedLat_v1"
    private let cachedLonKey = "weatherCachedLon_v1"

    private static let chinaCities: [String: (Double, Double)] = [
        "南宁": (22.8170, 108.3665),
        "河池": (24.6929, 108.0852),
        "柳州": (24.3255, 109.4160),
        "桂林": (25.2736, 110.2900),
        "北海": (21.4813, 109.1192),
        "北京": (39.9042, 116.4074),
        "上海": (31.2304, 121.4737),
        "广州": (23.1291, 113.2644),
        "深圳": (22.5431, 114.0579),
        "杭州": (30.2741, 120.1551),
        "成都": (30.5728, 104.0668),
        "武汉": (30.5928, 114.3055),
        "西安": (34.3416, 108.9398),
        "南京": (32.0603, 118.7969),
        "重庆": (29.5630, 106.5516),
        "苏州": (31.2989, 120.5853),
        "长沙": (28.2282, 112.9388),
        "天津": (39.3434, 117.3616),
        "郑州": (34.7466, 113.6253),
        "青岛": (36.0671, 120.3826),
        "厦门": (24.4798, 118.0894),
        "福州": (26.0745, 119.2965),
        "合肥": (31.8206, 117.2272),
        "济南": (36.6512, 117.1201),
        "沈阳": (41.8057, 123.4315),
        "大连": (38.9140, 121.6147),
        "哈尔滨": (45.8038, 126.5350),
        "长春": (43.8171, 125.3235),
        "昆明": (25.0389, 102.7183),
        "贵阳": (26.6470, 106.6302),
        "海口": (20.0440, 110.1999),
        "三亚": (18.2528, 109.5119),
        "珠海": (22.2710, 113.5767),
        "东莞": (23.0207, 113.7518),
        "佛山": (23.0215, 113.1214),
        "宁波": (29.8683, 121.5440),
        "无锡": (31.4912, 120.3119),
        "南昌": (28.6820, 115.8579),
        "石家庄": (38.0428, 114.5149),
        "太原": (37.8706, 112.5489),
        "兰州": (36.0611, 103.8343),
        "乌鲁木齐": (43.8256, 87.6168),
        "香港": (22.3193, 114.1694),
        "台北": (25.0330, 121.5654)
    ]

    public init() {}

    public func fetchLiveWeather() async -> WeatherSnapshot? {
        let city = await resolveCity()
        guard let (lat, lon) = await resolveCoordinates(for: city) else {
            return nil
        }
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,wind_speed_10m") else {
            return nil
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4.5)
        req.setValue("AgyPet/1.0", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = json["current"] as? [String: Any] else {
            return nil
        }

        let tempC = (current["temperature_2m"] as? NSNumber)?.doubleValue ?? 20.0
        let code = (current["weather_code"] as? NSNumber)?.intValue ?? 2
        let wind = (current["wind_speed_10m"] as? NSNumber)?.doubleValue ?? 0.0
        let (skin, condition) = WeatherSnapshot.mapSkin(wmoCode: code, tempC: tempC, windKmh: wind)
        return WeatherSnapshot(
            city: city,
            temperatureC: tempC,
            weatherCode: code,
            conditionText: condition,
            skin: skin,
            updatedAt: Date()
        )
    }

    private func normalizeCityName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["壮族自治区", "回族自治区", "维吾尔自治区", "自治区", "特别行政区", "地区", "自治州", "市"] {
            if name.hasSuffix(suffix) && name.count > suffix.count {
                name = String(name.dropLast(suffix.count))
            }
        }
        return name
    }

    private func resolveCity() async -> String {
        // 1) Tencent domestic IP endpoint (avoids foreign proxy egress)
        if let url = URL(string: "https://r.inews.qq.com/api/ip2city") {
            let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3.5)
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rawCity = json["city"] as? String {
                let city = normalizeCityName(rawCity)
                if !city.isEmpty {
                    defaults.set(city, forKey: cachedCityKey)
                    return city
                }
            }
        }

        // 2) PCOnline fallback (GB18030 encoded JSON)
        if let url = URL(string: "https://whois.pconline.com.cn/ipJson.jsp?json=true") {
            let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3.5)
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               http.statusCode == 200 {
                let gbEnc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
                let str = String(data: data, encoding: gbEnc) ?? String(data: data, encoding: .utf8) ?? ""
                if let start = str.firstIndex(of: "{"), let end = str.lastIndex(of: "}"), start <= end {
                    let jsonSlice = String(str[start...end])
                    if let jd = jsonSlice.data(using: .utf8),
                       let json = try? JSONSerialization.jsonObject(with: jd) as? [String: Any],
                       let rawCity = json["city"] as? String {
                        let city = normalizeCityName(rawCity)
                        if !city.isEmpty {
                            defaults.set(city, forKey: cachedCityKey)
                            return city
                        }
                    }
                }
            }
        }

        // 3) Cached or sensible default
        if let cached = defaults.string(forKey: cachedCityKey), !cached.isEmpty {
            return cached
        }
        return "北京"
    }

    private func resolveCoordinates(for city: String) async -> (Double, Double)? {
        if let coords = Self.chinaCities[city] {
            return coords
        }
        if let cachedCity = defaults.string(forKey: cachedCityKey), cachedCity == city,
           defaults.object(forKey: cachedLatKey) != nil,
           defaults.object(forKey: cachedLonKey) != nil {
            return (defaults.double(forKey: cachedLatKey), defaults.double(forKey: cachedLonKey))
        }

        guard let encoded = city.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(encoded)&count=1&language=zh&format=json") else {
            return Self.chinaCities["北京"]
        }
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4.0)
        if let (data, resp) = try? await URLSession.shared.data(for: req),
           let http = resp as? HTTPURLResponse,
           http.statusCode == 200,
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let results = json["results"] as? [[String: Any]],
           let first = results.first,
           let lat = (first["latitude"] as? NSNumber)?.doubleValue,
           let lon = (first["longitude"] as? NSNumber)?.doubleValue {
            defaults.set(city, forKey: cachedCityKey)
            defaults.set(lat, forKey: cachedLatKey)
            defaults.set(lon, forKey: cachedLonKey)
            return (lat, lon)
        }
        return Self.chinaCities["北京"]
    }
}
