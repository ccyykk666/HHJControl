import Foundation
import SwiftUI

@MainActor
final class AppDataStore: ObservableObject {
    @Published private(set) var favorites: [SavedPlace] = []
    @Published private(set) var records: [LocationRecord] = []

    private let directory: URL
    private var favoritesURL: URL { directory.appendingPathComponent("favorites.json") }
    private var recordsURL: URL { directory.appendingPathComponent("records.json") }
    private let encoder: JSONEncoder = { let value = JSONEncoder(); value.outputFormatting = [.prettyPrinted, .sortedKeys]; return value }()
    private let decoder = JSONDecoder()

    init(fileManager: FileManager = .default) {
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        directory = applicationSupport.appendingPathComponent("HHJControl", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        favorites = (try? load([SavedPlace].self, from: favoritesURL)) ?? []
        let loadedRecords = (try? load([LocationRecord].self, from: recordsURL)) ?? []
        let cleanedRecords = deduplicatedRecords(loadedRecords)
        records = cleanedRecords
        if cleanedRecords.count != loadedRecords.count {
            persist(cleanedRecords, to: recordsURL)
        }
    }

    func addFavorite(_ selection: LocationSelection, name: String? = nil) {
        favorites.insert(SavedPlace(name: name?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? selection.address, selection: selection), at: 0)
        persist(favorites, to: favoritesURL)
    }

    func isFavorite(_ selection: LocationSelection) -> Bool {
        favorites.contains { sameLocation($0.selection, selection) }
    }

    /// Returns the state after the change: `true` when the location is now saved.
    @discardableResult
    func toggleFavorite(_ selection: LocationSelection) -> Bool {
        if let index = favorites.firstIndex(where: { sameLocation($0.selection, selection) }) {
            favorites.remove(at: index)
            persist(favorites, to: favoritesURL)
            return false
        }

        addFavorite(selection)
        return true
    }

    func updateFavorite(_ place: SavedPlace) {
        guard let index = favorites.firstIndex(where: { $0.id == place.id }) else { return }
        favorites[index] = place
        persist(favorites, to: favoritesURL)
    }

    func removeFavorite(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        persist(favorites, to: favoritesURL)
    }

    func addRecord(_ record: LocationRecord) {
        var next = record
        if isPlaceholderAddress(next.selection.address),
           let existingNamed = records.first(where: { sameLocation($0.selection, next.selection) && !isPlaceholderAddress($0.selection.address) }) {
            next.selection.address = existingNamed.selection.address
        }
        records.removeAll { sameLocation($0.selection, next.selection) }
        records.insert(next, at: 0)
        if records.count > 100 { records.removeLast(records.count - 100) }
        persist(records, to: recordsURL)
    }

    func updateRecordAddress(for selection: LocationSelection, address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isPlaceholderAddress(trimmed) else { return }
        var changed = false
        for index in records.indices where sameLocation(records[index].selection, selection) {
            if isPlaceholderAddress(records[index].selection.address) {
                records[index].selection.address = trimmed
                changed = true
            }
        }
        if changed {
            persist(records, to: recordsURL)
        }
    }

    func removeRecord(at offsets: IndexSet) {
        records.remove(atOffsets: offsets)
        persist(records, to: recordsURL)
    }

    private func deduplicatedRecords(_ items: [LocationRecord]) -> [LocationRecord] {
        var result: [LocationRecord] = []
        for item in items {
            if let existingIndex = result.firstIndex(where: { sameLocation($0.selection, item.selection) }) {
                if isPlaceholderAddress(result[existingIndex].selection.address) && !isPlaceholderAddress(item.selection.address) {
                    result[existingIndex].selection.address = item.selection.address
                }
            } else {
                result.append(item)
            }
        }
        return result
    }

    private func isPlaceholderAddress(_ address: String) -> Bool {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            || trimmed == "正在获取地址…"
            || trimmed == "正在获取地址..."
            || trimmed == "拖动地图或搜索地点"
            || trimmed == "已选择的位置"
            || trimmed == "地图选点"
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        try decoder.decode(type, from: Data(contentsOf: url))
    }

    private func persist<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func sameLocation(_ lhs: LocationSelection, _ rhs: LocationSelection) -> Bool {
        abs(lhs.wgs84Latitude - rhs.wgs84Latitude) < 0.00001
            && abs(lhs.wgs84Longitude - rhs.wgs84Longitude) < 0.00001
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
