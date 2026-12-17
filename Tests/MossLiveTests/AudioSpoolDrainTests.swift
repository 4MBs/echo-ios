@testable import MossLive
import XCTest

final class AudioSpoolDrainTests: XCTestCase {
    func testOverlappingDrainsSendEachFrameExactlyOnceInOrder() async throws {
        let (client, spool) = try preparedClient()
        defer { spool.finish() }
        let first = Data([1, 2, 3])
        let second = Data([4, 5, 6])
        try spool.append(first)
        try spool.append(second)

        let wire = SuspendedFirstSend()
        let liveDrain = Task { await client.drainSpool { await wire.send($0) } }
        await wire.waitUntilFirstPacket()
        let stopDrain = Task { await client.drainSpool { await wire.send($0) } }
        // Give the competing caller a chance to enter while the synthetic
        // first network write is still deliberately suspended.
        try? await Task.sleep(for: .milliseconds(40))
        let sentBeforeRelease = await wire.packets
        await wire.release()
        await liveDrain.value
        await stopDrain.value
        let sent = await wire.packets

        XCTAssertEqual(sentBeforeRelease, [first])
        XCTAssertEqual(sent, [first, second])
        XCTAssertEqual(spool.status().pendingFrames, 0)
    }

    func testFailedSendLeavesTheFrameForTheNextDrain() async throws {
        let (client, spool) = try preparedClient()
        defer { spool.finish() }
        let packet = Data([7, 8, 9])
        try spool.append(packet)
        await client.drainSpool { _ in false }
        XCTAssertEqual(try spool.peek(), packet)
        await client.drainSpool { $0 == packet }
        XCTAssertEqual(spool.status().pendingFrames, 0)
    }

    private func preparedClient() throws -> (WebSocketClient, DiskAudioSpool) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let spool = DiskAudioSpool(root: root)
        _ = try spool.begin(id: UUID())
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return (WebSocketClient(spool: spool), spool)
    }
}

private actor SuspendedFirstSend {
    private(set) var packets: [Data] = []
    private var suspendedSend: CheckedContinuation<Void, Never>?
    private var firstPacketReceived: CheckedContinuation<Void, Never>?

    func send(_ packet: Data) async -> Bool {
        packets.append(packet)
        if packets.count == 1 {
            await withCheckedContinuation { continuation in
                suspendedSend = continuation
                firstPacketReceived?.resume()
                firstPacketReceived = nil
            }
        }
        return true
    }

    func waitUntilFirstPacket() async {
        guard packets.isEmpty else { return }
        await withCheckedContinuation { firstPacketReceived = $0 }
    }

    func release() {
        suspendedSend?.resume()
        suspendedSend = nil
    }
}
