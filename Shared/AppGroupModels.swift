import Foundation

enum AppGroupConfig {
    static let suiteName = "group.com.prakrittech.screenpact"
}

/// A named bucket of apps/categories the user tracks (e.g. "Social"). `selectionData` is an
/// encoded FamilyActivitySelection — opaque tokens that only resolve to real apps on this device.
struct TrackedGroup: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var dailyLimitMinutes: Int
    var selectionData: Data
    var colorHex: String
    var updatedBy: String?

    init(id: String = UUID().uuidString, name: String, dailyLimitMinutes: Int, selectionData: Data, colorHex: String = "#4C8BF5", updatedBy: String? = nil) {
        self.id = id
        self.name = name
        self.dailyLimitMinutes = dailyLimitMinutes
        self.selectionData = selectionData
        self.colorHex = colorHex
        self.updatedBy = updatedBy
    }
}

/// Coarse usage snapshot for one group, today. `step` is the last threshold minute reached
/// (15/30/45/...), never the exact minute — that's the privacy boundary for what can sync to Firestore.
struct ProgressStep: Codable, Equatable {
    var step: Int
    var limitHit: Bool
    var limitMinutes: Int
    var date: String // yyyy-MM-dd

    static func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = .current
        return f.string(from: Date())
    }
}

/// Written by the ShieldAction extension when the user taps "Request time from a friend".
/// The main app drains this queue and turns each draft into a Firestore unlockRequest.
struct UnlockRequestDraft: Codable, Identifiable, Equatable {
    let id: String
    let groupId: String
    let groupName: String
    let extraMinutes: Int
    let createdAt: Date

    init(id: String = UUID().uuidString, groupId: String, groupName: String, extraMinutes: Int = 15, createdAt: Date = Date()) {
        self.id = id
        self.groupId = groupId
        self.groupName = groupName
        self.extraMinutes = extraMinutes
        self.createdAt = createdAt
    }
}
