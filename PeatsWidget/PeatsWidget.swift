import WidgetKit
import SwiftUI

struct PeatsEntry: TimelineEntry {
    let date: Date
    let snapshot: DeviceSnapshot
}

struct PeatsProvider: TimelineProvider {
    func placeholder(in context: Context) -> PeatsEntry {
        PeatsEntry(date: Date(), snapshot: DeviceSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (PeatsEntry) -> Void) {
        completion(PeatsEntry(date: Date(), snapshot: SnapshotStore.shared.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PeatsEntry>) -> Void) {
        let current = SnapshotStore.shared.load()
        let entry = PeatsEntry(date: Date(), snapshot: current)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct PeatsWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PeatsProvider.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("PearlClip Pro")
                    .font(.caption.bold())
                    .foregroundStyle(.teal)
                Spacer()
                Text(entry.snapshot.activeProfile.rawValue)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                WidgetBatteryItem(label: "L", pct: entry.snapshot.leftBattery)
                WidgetBatteryItem(label: "R", pct: entry.snapshot.rightBattery)
                WidgetBatteryItem(label: "Case", pct: entry.snapshot.caseBattery)
            }
        }
        .padding()
        .containerBackground(.black, for: .widget)
    }
}

private struct WidgetBatteryItem: View {
    let label: String
    let pct: Int?

    var body: some View {
        VStack(spacing: 2) {
            Text(pct.map { "\($0)%" } ?? "--")
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

@main
struct PeatsWidget: Widget {
    let kind: String = "PeatsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PeatsProvider()) { entry in
            PeatsWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("PearlClip Status")
        .description("Pantau baterai Left, Right, Case dan profil suara PearlClip Pro.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}