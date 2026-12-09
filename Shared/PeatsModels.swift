import Foundation
import WidgetKit

enum SoundProfile: String, CaseIterable, Codable, Identifiable {
    case dynamicEQ = "Dynamic EQ"
    case bassBoost = "Bass Boost"
    case vocalClear = "Vocal Clarity"
    case lowLatency = "Game Mode"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .dynamicEQ: return "Adaptasi frekuensi dinamis & spatial feel"
        case .bassBoost: return "Penekanan sub-bass & low-mid"
        case .vocalClear: return "Kejelasan vokal & mid-high"
        case .lowLatency: return "Latensi rendah untuk game & video"
        }
    }

    var presetGains: [Double] {
        switch self {
        case .dynamicEQ: return [2.5, 2.0, 1.0, 0.0, 0.5, 1.0, 1.5, 2.0, 1.5, 1.0]
        case .bassBoost: return [6.0, 5.0, 3.5, 1.5, 0.0, -0.5, 0.0, 0.5, 1.0, 1.0]
        case .vocalClear: return [-1.5, -0.5, 1.0, 3.0, 4.5, 4.0, 2.5, 1.5, 1.0, 0.5]
        case .lowLatency: return [1.0, 1.5, 1.0, 0.5, 0.5, 1.0, 1.5, 1.5, 1.0, 1.0]
        }
    }
}

struct DeviceSnapshot: Codable, Equatable {
    var deviceName: String = "SOUNDPEATS PearlClip Pro"
    var isConnected: Bool = false
    var leftBattery: Int? = nil
    var rightBattery: Int? = nil
    var caseBattery: Int? = nil
    var activeProfile: SoundProfile = .dynamicEQ
    var eqBands: [Double] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    var acousticSealBias: Double = 0.0 // -6.0 dB (terbuka) s/d +6.0 dB (kompensasi low-end)
    var updatedAt: Date = Date()

    static let eqFrequencies: [String] = [
        "32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"
    ]
}

final class SnapshotStore {
    static let shared = SnapshotStore()
    private let suiteName = "group.com.alvito.peatscompanion"
    private let storageKey = "peats_device_snapshot_v1"

    private var defaults: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    func load() -> DeviceSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(DeviceSnapshot.self, from: data) else {
            return DeviceSnapshot()
        }
        return decoded
    }

    func save(_ snapshot: DeviceSnapshot) {
        var copy = snapshot
        copy.updatedAt = Date()
        if let encoded = try? JSONEncoder().encode(copy) {
            defaults.set(encoded, forKey: storageKey)
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}