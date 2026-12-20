import CoreLocation
import Foundation

@MainActor
private final class TestRadio: BluetoothTransport {
    var eventHandler: ((BluetoothTransportEvent) -> Void)?
    var writable = false
    var packets: [Data] = []
    var modes: [Bool] = []
    var connectedIDs: [UUID] = []
    var disconnectedIDs: [UUID] = []
    func prepare() {}
    func startScanning() {}
    func stopScanning() {}
    func connect(identifier: UUID) { connectedIDs.append(identifier) }
    func disconnect(identifier: UUID) { disconnectedIDs.append(identifier) }
    func discoverServices(_ serviceUUIDs: [String], identifier: UUID) {}
    func discoverCharacteristics(_ characteristicUUIDs: [String], serviceUUID: String, identifier: UUID) {}
    func setNotify(_ enabled: Bool, characteristicUUID: String, identifier: UUID) {}
    func write(_ data: Data, characteristicUUID: String, withResponse: Bool, identifier: UUID) throws {
        guard characteristicUUID == HHJProtocolConstants.locationWrite, writable || withResponse else { return }
        modes.append(withResponse)
        packets.append(data)
        if !withResponse { eventHandler?(.writeSubmitted(identifier, characteristic: characteristicUUID)) }
    }

    func authenticate(_ id: UUID, responses: Bool) {
        typealias C = HHJProtocolConstants
        eventHandler?(.connected(id))
        eventHandler?(.services(id, [C.authService, C.dataService], nil))
        eventHandler?(.characteristics(id, service: C.authService, values: [
            .init(uuid: C.authWrite, canWriteWithResponse: true, canWriteWithoutResponse: false, canNotify: false),
            .init(uuid: C.authNotify, canWriteWithResponse: false, canWriteWithoutResponse: false, canNotify: true)
        ], error: nil))
        eventHandler?(.characteristics(id, service: C.dataService, values: [
            .init(uuid: C.locationWrite, canWriteWithResponse: responses, canWriteWithoutResponse: true, canNotify: false)
        ], error: nil))
        eventHandler?(.notificationState(id, characteristic: C.authNotify, enabled: true, error: nil))
        eventHandler?(.received(id, characteristic: C.authNotify, data: Data(C.authSuccess.utf8)))
    }
}

@MainActor
func runStreamChecks() throws {
    let radio = TestRadio()
    let device = UUID()
    let suite = "stream-tests-" + device.uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var clock = Date(timeIntervalSince1970: 1_700_000_000)
    let controller = HHJBluetoothController(
        transport: radio,
        defaults: defaults,
        minimumWriteInterval: 0.5,
        now: { clock }
    )
    controller.connect(to: device)
    radio.authenticate(device, responses: false)
    let first = LocationSelection(mapCoordinate: .init(latitude: 10, longitude: 20))
    let second = LocationSelection(mapCoordinate: .init(latitude: 30, longitude: 40))

    // Backpressure defers write until readyForWrite and keeps the latest target.
    try controller.startLocationStreaming(first)
    try controller.startLocationStreaming(second)
    precondition(controller.delivery == .waiting && radio.packets.isEmpty)
    radio.writable = true
    radio.eventHandler?(.readyForWrite(device))
    precondition(controller.delivery == .submitted && radio.packets.count == 1 && controller.deliveryConfirmationCount == 1)
    precondition(String(decoding: radio.packets[0], as: UTF8.self).contains("3000.000000,N,04000.000000,E"))

    // Pacing defers a rapid target switch within minimumWriteInterval.
    clock = clock.addingTimeInterval(0.1)
    try controller.startLocationStreaming(first)
    precondition(controller.delivery == .waiting && radio.packets.count == 1)

    // Unexpected disconnect pauses streaming and resumes after reconnect.
    clock = clock.addingTimeInterval(1.0)
    radio.eventHandler?(.disconnected(device, nil))
    precondition(controller.delivery == .paused)
    radio.authenticate(device, responses: true)
    precondition(radio.modes == [false, true])
    precondition(controller.deliveryConfirmationCount == 1)
    radio.eventHandler?(.writeCompleted(device, characteristic: HHJProtocolConstants.locationWrite, error: nil))
    precondition(controller.writeReceipt == "蓝牙写入已确认" && controller.delivery == .submitted && controller.deliveryConfirmationCount == 2)

    // Write-response rejection falls back to unacknowledged writes.
    clock = clock.addingTimeInterval(1.0)
    try controller.startLocationStreaming(first)
    radio.eventHandler?(.writeCompleted(device, characteristic: HHJProtocolConstants.locationWrite, error: "Rejected"))
    precondition(radio.modes == [false, true, true, false] && controller.canSendLocation)

    // Background handoff disconnects BLE so the dongle resumes autonomous iAP2 replay,
    // preserves the target without triggering background reconnects, and reconnects on foreground return.
    var handoffDone = false
    let disconnectsBefore = radio.disconnectedIDs.count
    let connectsBefore = radio.connectedIDs.count
    controller.setForeground(false) { handoffDone = true }
    controller.completeBackgroundHandoffNow()
    precondition(radio.disconnectedIDs.count == disconnectsBefore + 1)
    radio.eventHandler?(.disconnected(device, nil))
    precondition(handoffDone && controller.state == .idle && controller.streamingTarget == first)
    controller.setForeground(true)
    precondition(controller.state == .connecting && radio.connectedIDs.count == connectsBefore + 1)
    radio.authenticate(device, responses: true)
    precondition(controller.state == .ready && controller.streamingTarget == first)

    // Manual disconnect clears streaming and ignores stale readyForWrite events.
    let countBeforeManualDisconnect = radio.packets.count
    controller.disconnect()
    radio.writable = true
    controller.connect(to: UUID())
    radio.eventHandler?(.readyForWrite(device))
    precondition(controller.streamingTarget == nil && radio.packets.count == countBeforeManualDisconnect)
}
