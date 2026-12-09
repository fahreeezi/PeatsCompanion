import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var ble: BLEManager
    @State private var rawHexInput: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    statusBarCard
                    batteryGridCard
                    soundProfileCard
                    acousticSealCard
                    equalizerCard
                    hexConsoleCard
                }
                .padding()
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("PeatsCompanion")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { ble.startScan() }) {
                        Image(systemName: "arrow.clockwise")
                            .foregroundStyle(.teal)
                    }
                }
            }
        }
    }

    private var statusBarCard: some View {
        HStack {
            Circle()
                .fill(ble.snapshot.isConnected ? Color.teal : Color.orange)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(ble.snapshot.deviceName)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(ble.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(ble.snapshot.isConnected ? "Terhubung" : "Scan") {
                ble.startScan()
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
    }

    private var batteryGridCard: some View {
        HStack(spacing: 12) {
            BatteryTile(title: "Left Bud", value: ble.snapshot.leftBattery, icon: "earbud.left")
            BatteryTile(title: "Right Bud", value: ble.snapshot.rightBattery, icon: "earbud.right")
            BatteryTile(title: "Case", value: ble.snapshot.caseBattery, icon: "case.fill")
        }
    }

    private var soundProfileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sound Profile")
                .font(.headline)
                .foregroundStyle(.white)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(SoundProfile.allCases) { profile in
                    let selected = ble.snapshot.activeProfile == profile
                    Button(action: { ble.applyProfile(profile) }) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(profile.rawValue)
                                .font(.subheadline.bold())
                                .foregroundStyle(selected ? .black : .white)
                            Text(profile.subtitle)
                                .font(.caption2)
                                .foregroundStyle(selected ? .black.opacity(0.8) : .secondary)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(selected ? Color.teal : Color(.systemGray6).opacity(0.16),
                                    in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    private var acousticSealCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kompensasi Kekedapan (Open-Ear Seal)")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Text(String(format: "%+.1f dB", ble.snapshot.acousticSealBias))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.teal)
            }
            Text("Menyesuaikan kompensasi low-end (32–250 Hz) karena desain clip-on terbuka tanpa ANC fisik.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Slider(value: Binding(
                get: { ble.snapshot.acousticSealBias },
                set: { ble.updateAcousticSealBias($0) }
            ), in: -6.0...6.0, step: 0.5)
            .tint(.teal)
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
    }

    private var equalizerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("10-Band Equalizer")
                .font(.headline)
                .foregroundStyle(.white)

            ForEach(0..<10, id: \.self) { idx in
                let freq = DeviceSnapshot.eqFrequencies[idx]
                let gain = ble.snapshot.eqBands[idx]
                HStack(spacing: 10) {
                    Text(freq)
                        .font(.caption.monospacedDigit())
                        .frame(width: 36, alignment: .leading)
                        .foregroundStyle(.secondary)
                    Slider(value: Binding(
                        get: { ble.snapshot.eqBands[idx] },
                        set: { ble.updateEQBand(index: idx, gain: $0) }
                    ), in: -12.0...12.0, step: 1.0)
                    .tint(.teal)
                    Text(String(format: "%+.0f", gain))
                        .font(.caption.monospacedDigit())
                        .frame(width: 32, alignment: .trailing)
                        .foregroundStyle(.white)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
    }

    private var hexConsoleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BLE Hex Packet Monitor")
                .font(.headline)
                .foregroundStyle(.white)

            HStack {
                TextField("Kirim hex (mis. AA 55 ...)", text: $rawHexInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                Button("Kirim") {
                    ble.sendRawHex(rawHexInput)
                    rawHexInput = ""
                }
                .buttonStyle(.bordered)
                .tint(.teal)
            }

            ForEach(ble.hexLogs.prefix(8), id: \.self) { line in
                Text(line)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .background(Color(.systemGray6).opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct BatteryTile: View {
    let title: String
    let value: Int?
    let icon: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.teal)
            Text(value.map { "\($0)%" } ?? "--")
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(.systemGray6).opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
    }
}
