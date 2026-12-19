import Foundation

enum CountryCities {
    private struct City: Decodable {
        let name: String
        let english: String
        let lat: Double
        let lon: Double
    }

    private static let cities: [String: [City]] = {
        guard let url = Bundle.main.url(forResource: "CountryCities", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let values = try? JSONDecoder().decode([String: [City]].self, from: data) else { return [:] }
        return values
    }()

    private static let countryCodes: [String: String] = {
        var codes = ["泰王国": "TH", "ประเทศไทย": "TH"]
        for locale in [Locale(identifier: "zh_Hans"), Locale(identifier: "zh_Hant"), Locale(identifier: "en")] {
            for code in cities.keys {
                if let name = locale.localizedString(forRegionCode: code) {
                    codes[name.lowercased()] = code
                }
            }
        }
        return codes
    }()

    static func matches(_ text: String) -> [SearchResolvedPlace] {
        guard let code = countryCodes[text.lowercased()], let matches = cities[code] else { return [] }
        let country = Locale(identifier: "zh_Hans").localizedString(forRegionCode: code) ?? text
        return matches.map { city in
            let detail = city.name == city.english ? country : "\(country) · \(city.english)"
            return SearchResolvedPlace(
                id: "city-\(code)-\(city.lat)-\(city.lon)", mapItem: nil,
                coordinate: .init(latitude: city.lat, longitude: city.lon),
                title: city.name, subtitle: detail, administrativeArea: "\(country) \(city.name)"
            )
        }
    }
}
