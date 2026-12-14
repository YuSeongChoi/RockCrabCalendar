import Foundation

public enum QWERFavoriteSchedules {
    public static func load(from store: UserDefaults) -> Set<UUID> {
        Set((store.stringArray(forKey: AppStorageKeys.qwerFavoriteScheduleIDs) ?? []).compactMap(UUID.init(uuidString:)))
    }

    public static func toggle(_ id: UUID, in current: Set<UUID>, store: UserDefaults) -> Set<UUID> {
        var updated = current
        if updated.remove(id) == nil {
            updated.insert(id)
        }
        store.set(updated.map(\.uuidString).sorted(), forKey: AppStorageKeys.qwerFavoriteScheduleIDs)
        return updated
    }
}
