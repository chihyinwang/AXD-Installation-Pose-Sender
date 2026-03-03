import SwiftUI

struct ContentView: View {
    @StateObject private var tracker = PoseTracker(
        deviceID: "left_phone",
        host: "192.168.1.162",
        port: 7777
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("iPhone Pose Sender")
                .font(.title2).bold()

            Group {
                Text(String(format: "x: %.3f m", tracker.x))
                Text(String(format: "y: %.3f m", tracker.y))
                Text(String(format: "z: %.3f m", tracker.z))
                Text(String(format: "raiseAngle: %.1f°", tracker.raiseAngleDegrees))
                Text(String(format: "update: %.1f Hz", tracker.hz))
                Text("packets sent: \(tracker.packetCount)")
            }
            .font(.system(.body, design: .monospaced))

            HStack(spacing: 10) {
                Text(tracker.isHandRaised ? "Hand Raised: YES" : "Hand Raised: NO")
                    .font(.headline)
                    .foregroundStyle(tracker.isHandRaised ? .green : .red)
                Button("Recalibrate") {
                    tracker.recalibrateBaseline()
                }
            }

            Text("Recalibrate at rest, then raise your arm to about 45 degrees.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .onAppear { tracker.start() }
        .onDisappear { tracker.stop() }
    }
}
