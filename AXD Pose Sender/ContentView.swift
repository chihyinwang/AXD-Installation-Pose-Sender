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
                Text(String(format: "raiseAngle: %.1f°", tracker.raiseAngleDegrees))
                Text(String(format: "wristOut: %.1f°", tracker.wristOutDegrees))
            }
            .font(.system(.body, design: .monospaced))

            HStack(spacing: 10) {
                Button("Left") {
                    tracker.setArmMode(.left)
                }
                .buttonStyle(.borderedProminent)
                .tint(tracker.armMode == .left ? .blue : .gray)

                Button("Right") {
                    tracker.setArmMode(.right)
                }
                .buttonStyle(.borderedProminent)
                .tint(tracker.armMode == .right ? .blue : .gray)

                Text("State: \(tracker.armPoseState.rawValue)")
                    .font(.headline)
                    .foregroundStyle(colorForState(tracker.armPoseState))

                Button("Recalibrate") {
                    tracker.recalibrateBaseline()
                }
            }

            Text("Recalibrate with arm forward and screen up. Rotate wrist outward for Shoot, then raise arm ~30° for Swing.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .onAppear { tracker.start() }
        .onDisappear { tracker.stop() }
    }

    private func colorForState(_ state: ArmPoseState) -> Color {
        switch state {
        case .neutral:
            .red
        case .shoot:
            .orange
        case .swing:
            .green
        }
    }
}
