import CoreLocation
import Foundation

@main
struct CoordinateChecks {
    @MainActor
    static func main() throws {
        precondition(CoordinateLabel.latitude(24.418975) == "24.42°N")
        precondition(CoordinateLabel.longitude(111.503385) == "111.50°E")
        precondition(CoordinateLabel.latitude(-33.8688) == "33.87°S")
        precondition(CoordinateLabel.longitude(-0.1278) == "0.13°W")
        precondition(CoordinateLabel.longitude(-0.0) == "0.00°")
        let overseas = [(37.5665, 126.9780), (13.7563, 100.5018), (1.3521, 103.8198),
                        (21.0285, 105.8542), (34.6937, 135.5023), (22.3193, 114.1694),
                        (25.033, 121.5654), (51.5074, -0.1278), (-33.8688, 151.2093)]
        for (lat, lon) in overseas {
            let point = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            precondition(!CoordinateConverter.usesGCJ02(point))
            let gps = MapCoordinateReference.gcj02.wgs84Coordinate(forDisplay: point)
            precondition(gps.latitude == lat && gps.longitude == lon)
            let display = MapCoordinateReference.gcj02.displayCoordinate(forWGS84: point)
            precondition(display.latitude == lat && display.longitude == lon)
        }
        for (lat, lon) in [(23.1291, 113.2644), (39.9042, 116.4074), (31.2304, 121.4737),
                           (18.2528, 109.5119), (22.5431, 114.0579)] {
            let point = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            precondition(CoordinateConverter.usesGCJ02(point))
            let display = MapCoordinateReference.gcj02.displayCoordinate(forWGS84: point)
            precondition(abs(display.longitude - lon) > 0.001)
            let gps = MapCoordinateReference.gcj02.wgs84Coordinate(forDisplay: display)
            precondition(abs(gps.latitude - lat) < 1e-7 && abs(gps.longitude - lon) < 1e-7)
            var selection = LocationSelection(mapCoordinate: display, wgs84Coordinate: gps)
            let now = Date()
            let before = try HHJPacketEncoder.locationPayload(selection: selection, date: now)
            selection.updateMapCoordinate(MapCoordinateReference.wgs84.displayCoordinate(forWGS84: gps))
            let after = try HHJPacketEncoder.locationPayload(selection: selection, date: now)
            precondition(before == after)
        }
        let point = CLLocationCoordinate2D(latitude: -1.25, longitude: -0.125)
        let packet = try HHJPacketEncoder.locationPayload(selection: LocationSelection(mapCoordinate: point), date: Date())
        precondition(String(decoding: packet, as: UTF8.self).contains("0115.000000,S,00007.500000,W"))
        precondition(HHJPacketEncoder.degreeMinutes(9.9999999999) == "1000.000000")
        let instant = ISO8601DateFormatter().date(from: "2026-01-31T23:04:05Z")!
        let data = try HHJPacketEncoder.locationPayload(selection: LocationSelection(mapCoordinate: point), date: instant)
        let sentence = String(decoding: data, as: UTF8.self)
        precondition(sentence.contains("$GPGGA,230405.0,") && sentence.contains("$GPRMC,230405.0,A,"))
        precondition(sentence.contains(",1,09,0.6,") && !sentence.contains(",1,,09,"))
        precondition(sentence.contains(",310126,"))
        try runStreamChecks()
        print("Coordinate, UTC and BLE stream checks passed")
    }
}
