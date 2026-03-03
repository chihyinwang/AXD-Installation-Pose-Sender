import Foundation
import Network

final class UDPPoseSender {
    private let queue = DispatchQueue(label: "udp.pose.sender")
    private var connection: NWConnection?

    init(host: String = "192.168.1.100", port: UInt16 = 7777) {
        connect(host: host, port: port)
    }

    func connect(host: String, port: UInt16) {
        let endpointHost = NWEndpoint.Host(host)
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { return }

        connection?.cancel()
        connection = NWConnection(host: endpointHost, port: endpointPort, using: .udp)
        connection?.stateUpdateHandler = { state in
            print("[udp] state=\(state)")
        }
        connection?.start(queue: queue)
    }

    func send(_ packet: PosePacket) {
        guard let connection else { return }

        do {
            let data = try JSONEncoder().encode(packet)
            connection.send(content: data, completion: .contentProcessed { error in
                if let error {
                    print("[udp] send error: \(error)")
                }
            })
        } catch {
            print("[udp] encode error: \(error)")
        }
    }
}

