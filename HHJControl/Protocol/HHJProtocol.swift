import CoreLocation
import Foundation

enum HHJProtocolConstants {
    static let authService = "0000FAA1-0000-1000-8000-00805F8C12AB"
    static let authWrite = "000021E1-0000-1000-8000-00805F8A12FB"
    static let authNotify = "000021E2-0000-1000-8000-00805F8A12FB"
    static let dataService = "0000FBB2-0000-1000-8000-00805F8C12AB"
    static let locationWrite = "000032E1-0000-1000-8000-00805F8A12FB"
    static let authSuffix = "_dsfds123"
    static let authSuccess = "authSuc"
}

enum HHJPacketError: LocalizedError, Equatable {
    case invalidCoordinate
    case invalidAltitude

    var errorDescription: String? {
        switch self {
        case .invalidCoordinate: "经纬度超出有效范围"
        case .invalidAltitude: "海拔必须在 -500 到 9000 米之间"
        }
    }
}

enum HHJPacketEncoder {
    static func authPayload(at date: Date) -> Data {
        Data("\(Int(date.timeIntervalSince1970))\(HHJProtocolConstants.authSuffix)".utf8)
    }

    static func locationPayload(selection: LocationSelection, date: Date) throws -> Data {
        guard (-90...90).contains(selection.wgs84Latitude), (-180...180).contains(selection.wgs84Longitude) else {
            throw HHJPacketError.invalidCoordinate
        }
        guard (-500...9000).contains(selection.altitude) else { throw HHJPacketError.invalidAltitude }

        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_US_POSIX")
        timeFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        timeFormatter.dateFormat = "HHmmss"
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateFormatter.dateFormat = "ddMMyy"

        let time = timeFormatter.string(from: date) + ".0"
        let day = dateFormatter.string(from: date)
        let latitude = degreeMinutes(selection.wgs84Latitude)
        let longitude = degreeMinutes(selection.wgs84Longitude, longitude: true)
        let northSouth = selection.wgs84Latitude >= 0 ? "N" : "S"
        let eastWest = selection.wgs84Longitude >= 0 ? "E" : "W"
        let altitude = String(format: "%.1f", selection.altitude)

        let gga = "$GPGGA,\(time),\(latitude),\(northSouth),\(longitude),\(eastWest),1,,09,0.6,\(altitude),M,-27.0,M,,"
        let rmc = "$GPRMC,\(time),A,\(latitude),\(northSouth),\(longitude),\(eastWest),0.0,26.1,\(day),0.0,E,A"
        return Data((gga + rmc).utf8)
    }

    static func degreeMinutes(_ value: Double, longitude: Bool = false) -> String {
        // Round before splitting so 59.9999999 minutes carries into the next degree.
        let units = Int((abs(value) * 60_000_000).rounded())
        let degrees = units / 60_000_000
        let minutes = units / 1_000_000 % 60
        return String(format: longitude ? "%03d%02d.%06d" : "%02d%02d.%06d",
                      degrees, minutes, units % 1_000_000)
    }
}

enum CoordinateConverter {
    // Natural Earth 1:10m land polygons, stored as closed longitude/latitude rings.
    private static let rings: [[[Double]]] = {
        guard let url = Bundle.main.url(forResource: "GCJRegion", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let polygons = try? JSONDecoder().decode([[[Double]]].self, from: data) else {
            assertionFailure("Missing GCJRegion.json")
            return []
        }
        return polygons
    }()

    static func usesGCJ02(_ coordinate: CLLocationCoordinate2D) -> Bool {
        let x = coordinate.longitude, y = coordinate.latitude
        guard (72...138).contains(x), (0...56).contains(y) else { return false }
        return rings.contains { ring in
            var inside = false
            for (a, b) in zip(ring, ring.dropFirst()) where (a[1] > y) != (b[1] > y) {
                let crossing = a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1])
                if x < crossing { inside.toggle() }
            }
            return inside
        }
    }

    static func wgs84ToGCJ02(_ coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard usesGCJ02(coordinate) else { return coordinate }
        let delta = transform(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return .init(latitude: coordinate.latitude + delta.latitude, longitude: coordinate.longitude + delta.longitude)
    }

    static func gcj02ToWGS84(_ coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard usesGCJ02(coordinate) else { return coordinate }

        var estimate = coordinate
        for _ in 0..<6 {
            // Keep the same transform for the entire inverse, including near coastlines.
            let delta = transform(latitude: estimate.latitude, longitude: estimate.longitude)
            let projected = CLLocationCoordinate2D(latitude: estimate.latitude + delta.latitude,
                                                   longitude: estimate.longitude + delta.longitude)
            let latitudeError = projected.latitude - coordinate.latitude
            let longitudeError = projected.longitude - coordinate.longitude
            estimate.latitude -= latitudeError
            estimate.longitude -= longitudeError
            if abs(latitudeError) < 0.0000001, abs(longitudeError) < 0.0000001 { break }
        }
        return estimate
    }

    private static func transform(latitude: Double, longitude: Double) -> CLLocationCoordinate2D {
        let a = 6_378_245.0
        let eccentricity = 0.00669342162296594323
        let x = longitude - 105.0
        let y = latitude - 35.0
        var latitudeDelta = -100 + 2 * x + 3 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        latitudeDelta += (20 * sin(6 * x * .pi) + 20 * sin(2 * x * .pi)) * 2 / 3
        latitudeDelta += (20 * sin(y * .pi) + 40 * sin(y / 3 * .pi)) * 2 / 3
        latitudeDelta += (160 * sin(y / 12 * .pi) + 320 * sin(y * .pi / 30)) * 2 / 3
        var longitudeDelta = 300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        longitudeDelta += (20 * sin(6 * x * .pi) + 20 * sin(2 * x * .pi)) * 2 / 3
        longitudeDelta += (20 * sin(x * .pi) + 40 * sin(x / 3 * .pi)) * 2 / 3
        longitudeDelta += (150 * sin(x / 12 * .pi) + 300 * sin(x / 30 * .pi)) * 2 / 3
        let radians = latitude / 180 * .pi
        var magic = sin(radians)
        magic = 1 - eccentricity * magic * magic
        let sqrtMagic = sqrt(magic)
        latitudeDelta = latitudeDelta * 180 / ((a * (1 - eccentricity)) / (magic * sqrtMagic) * .pi)
        longitudeDelta = longitudeDelta * 180 / (a / sqrtMagic * cos(radians) * .pi)
        return .init(latitude: latitudeDelta, longitude: longitudeDelta)
    }
}

enum MapCoordinateReference: String, Codable, Sendable {
    case wgs84
    case gcj02

    func displayCoordinate(forWGS84 coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        self == .gcj02 ? CoordinateConverter.wgs84ToGCJ02(coordinate) : coordinate
    }

    func wgs84Coordinate(forDisplay coordinate: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        self == .gcj02 ? CoordinateConverter.gcj02ToWGS84(coordinate) : coordinate
    }
}
