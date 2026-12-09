import Foundation
import CoreBluetooth
import Combine

@MainActor
final class BLEManager: NSObject, ObservableObject {
    @Published var snapshot: DeviceSnapshot = SnapshotStore.shared.load()
    @Published var statusText: String = "Siap memindai"
    @Published var hexLogs: [String] = []

    private var centralManager: CBCentralManager?
    private var connectedPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?

    private let controlServiceUUID = CBUUID(string: "00001100-D102-11E1-9B23-00025B00A5A5")
    private let secondaryServiceUUID = CBUUID(string: "FF12")
    private let targetCharUUIDs: Set<CBUUID> = [
        CBUUID(string: "1101"),
        CBUUID(string: "1102"),
        CBUUID(string: "FF14"),
        CBUUID(string: "FF15")
    ]

    override init() {
        super.init()
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func startScan() {
        guard let cm = centralManager, cm.state == .poweredOn else {
            statusText = "Aktifkan Bluetooth iPhone"
            return
        }
        statusText = "Mencari PearlClip Pro..."
        cm.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        centralManager?.stopScan()
    }

    func applyProfile(_ profile: SoundProfile) {
        snapshot.activeProfile = profile
        snapshot.eqBands = profile.presetGains
        persistAndSendEQ()
    }

    func updateEQBand(index: Int, gain: Double) {
        guard snapshot.eqBands.indices.contains(index) else { return }
        snapshot.eqBands[index] = gain
        persistAndSendEQ()
    }

    func updateAcousticSealBias(_ bias: Double) {
        snapshot.acousticSealBias = bias
        persistAndSendEQ()
    }

    func sendRawHex(_ hexString: String) {
        let cleaned = hexString.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "0x", with: "")
        var bytes = [UInt8]()
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let nextIdx = cleaned.index(idx, offsetBy: 2, limitedBy: cleaned.endIndex) ?? cleaned.endIndex
            if let byte = UInt8(cleaned[idx..<nextIdx], radix: 16) {
                bytes.append(byte)
            }
            idx = nextIdx
        }
        guard !bytes.isEmpty else { return }
        sendPayload(Data(bytes), tag: "TX-RAW")
    }

    private func persistAndSendEQ() {
        SnapshotStore.shared.save(snapshot)
        // Kompensasi low-end (32Hz - 250Hz) menyesuaikan karakter open-ear clip-on
        let effectiveBands: [Int8] = snapshot.eqBands.enumerated().map { idx, val in
            let sealOffset = idx < 4 ? snapshot.acousticSealBias : 0
            let clamped = max(-12.0, min(12.0, val + sealOffset))
            return Int8(clamped.rounded())
        }
        let encodedGains = effectiveBands.map { UInt8(bitPattern: $0) }
        var packet: [UInt8] = [0xAA, 0x55, 0x03, UInt8(encodedGains.count + 1)]
        packet.append(contentsOf: encodedGains)
        let checksum = packet.reduce(0) { $0 &+ $1 }
        packet.append(checksum)
        sendPayload(Data(packet), tag: "TX-EQ")
    }

    private func sendPayload(_ data: Data, tag: String) {
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        appendLog("\(tag): \(hex)")
        guard let peripheral = connectedPeripheral, let char = writeCharacteristic else { return }
        let writeType: CBCharacteristicWriteType = char.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(data, for: char, type: writeType)
    }

    private func parseIncomingPacket(_ data: Data) {
        let bytes = [UInt8](data)
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        appendLog("RX: \(hex)")

        // Deteksi heksadesimal baterai (0..100) pada byte status umum
        for i in 0..<bytes.count {
            if bytes[i] == 0x01 || bytes[i] == 0x02 || bytes[i] == 0x04 {
                if i + 2 < bytes.count, bytes[i + 1] <= 100, bytes[i + 2] <= 100 {
                    snapshot.leftBattery = Int(bytes[i + 1])
                    snapshot.rightBattery = Int(bytes[i + 2])
                    if i + 3 < bytes.count, bytes[i + 3] <= 100 {
                        snapshot.caseBattery = Int(bytes[i + 3])
                    }
                    SnapshotStore.shared.save(snapshot)
                    break
                }
            }
        }
    }

    private func appendLog(_ line: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let entry = "[\(formatter.string(from: Date()))] \(line)"
        hexLogs.insert(entry, at: 0)
        if hexLogs.count > 40 {
            hexLogs.removeLast()
        }
    }
}

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            if central.state == .poweredOn {
                statusText = "Bluetooth aktif — siap scan"
                startScan()
            } else {
                statusText = "Bluetooth tidak aktif"
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                   didDiscover peripheral: CBPeripheral,
                                   advertisementData: [String: Any],
                                   rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        Task { @MainActor in
            if name.localizedCaseInsensitiveContains("PearlClip") || name.localizedCaseInsensitiveContains("SOUNDPEATS") {
                self.snapshot.deviceName = name.isEmpty ? "SOUNDPEATS PearlClip Pro" : name
                self.statusText = "Menghubungkan ke \(self.snapshot.deviceName)..."
                self.connectedPeripheral = peripheral
                peripheral.delegate = self
                central.stopScan()
                central.connect(peripheral, options: nil)
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.snapshot.isConnected = true
            self.statusText = "Terhubung"
            SnapshotStore.shared.save(self.snapshot)
            peripheral.discoverServices([self.controlServiceUUID, self.secondaryServiceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                   didDisconnectPeripheral peripheral: CBPeripheral,
                                   error: Error?) {
        Task { @MainActor in
            self.snapshot.isConnected = false
            self.statusText = "Terputus — memindai ulang..."
            SnapshotStore.shared.save(self.snapshot)
            self.startScan()
        }
    }
}

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        Task { @MainActor in
            for service in services {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        guard let characteristics = service.characteristics else { return }
        Task { @MainActor in
            for char in characteristics {
                let uuidUpper = char.uuid.uuidString.uppercased()
                let isTarget = self.targetCharUUIDs.contains(char.uuid)
                    || uuidUpper.hasPrefix("1101") || uuidUpper.hasPrefix("1102")
                    || uuidUpper.hasPrefix("FF14") || uuidUpper.hasPrefix("FF15")

                if isTarget {
                    if char.properties.contains(.write) || char.properties.contains(.writeWithoutResponse) {
                        if self.writeCharacteristic == nil {
                            self.writeCharacteristic = char
                        }
                    }
                    if char.properties.contains(.notify) || char.properties.contains(.indicate) {
                        peripheral.setNotifyValue(true, for: char)
                    }
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        guard let data = characteristic.value else { return }
        Task { @MainActor in
            self.parseIncomingPacket(data)
        }
    }
}