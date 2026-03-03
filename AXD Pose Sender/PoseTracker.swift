import Foundation
import CoreMotion
import simd
import Combine

@MainActor
final class PoseTracker: ObservableObject {
    @Published var x: Float = 0
    @Published var y: Float = 0
    @Published var z: Float = 0
    @Published var hz: Float = 0
    @Published var packetCount: Int = 0
    @Published var raiseAngleDegrees: Float = 0
    @Published var isHandRaised: Bool = false

    private let motionManager = CMMotionManager()
    private let motionQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "pose.motion.queue"
        return queue
    }()
    private let sender: UDPPoseSender
    private let deviceID: String

    private var velocity = SIMD3<Float>(repeating: 0)
    private var position = SIMD3<Float>(repeating: 0)
    private var lastSampleTime: TimeInterval = 0
    private var lastSendTime: TimeInterval = 0
    private var smoothedHz: Float = 0
    private let sendInterval: TimeInterval = 1.0 / 30.0
    private var latestAttitude = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
    private var baselineAttitude = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
    private var isBaselineSet = false
    private let raiseEnterThresholdDegrees: Float = 40
    private let raiseExitThresholdDegrees: Float = 30

    init(
        deviceID: String = "left_phone",
        host: String = "192.168.1.162",
        port: UInt16 = 7777
    ) {
        self.deviceID = deviceID
        self.sender = UDPPoseSender(host: host, port: port)
    }

    func start() {
        guard motionManager.isDeviceMotionAvailable else {
            print("[pose] DeviceMotion is not available on this device.")
            return
        }

        velocity = .zero
        position = .zero
        x = 0
        y = 0
        z = 0
        hz = 0
        packetCount = 0
        raiseAngleDegrees = 0
        isHandRaised = false
        lastSampleTime = 0
        lastSendTime = 0
        smoothedHz = 0
        latestAttitude = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
        baselineAttitude = latestAttitude
        isBaselineSet = false

        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates(
            using: .xArbitraryCorrectedZVertical,
            to: motionQueue
        ) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                print("[pose] motion error: \(error)")
                return
            }
            guard let motion else { return }
            self.handleDeviceMotion(motion)
        }
        print("[pose] CoreMotion started")
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
        print("[pose] CoreMotion stopped")
    }

    func recalibrateBaseline() {
        baselineAttitude = latestAttitude
        isBaselineSet = true
        raiseAngleDegrees = 0
        isHandRaised = false
    }

    nonisolated private func handleDeviceMotion(_ motion: CMDeviceMotion) {
        let now = motion.timestamp
        let quaternion = motion.attitude.quaternion
        let currentAttitude = simd_normalize(
            simd_quatf(
                ix: Float(quaternion.x),
                iy: Float(quaternion.y),
                iz: Float(quaternion.z),
                r: Float(quaternion.w)
            )
        )

        let ax = motion.userAcceleration.x * 9.80665
        let ay = motion.userAcceleration.y * 9.80665
        let az = motion.userAcceleration.z * 9.80665

        let r = motion.attitude.rotationMatrix
        let worldAccel = SIMD3<Float>(
            Float(r.m11 * ax + r.m21 * ay + r.m31 * az),
            Float(r.m12 * ax + r.m22 * ay + r.m32 * az),
            Float(r.m13 * ax + r.m23 * ay + r.m33 * az)
        )

        Task { @MainActor in
            if lastSampleTime > 0 {
                let dt = max(now - lastSampleTime, 0.0001)
                let instantHz = Float(1.0 / dt)
                smoothedHz = smoothedHz == 0 ? instantHz : (smoothedHz * 0.9 + instantHz * 0.1)
                hz = smoothedHz

                velocity += worldAccel * Float(dt)

                // Damp the integrated signal to keep rough gesture-scale movement stable.
                let velocityDamping = max(0, 1 - Float(dt) * 3.0)
                let positionDamping = max(0, 1 - Float(dt) * 0.8)
                velocity *= velocityDamping
                position += velocity * Float(dt)
                position *= positionDamping
            }
            lastSampleTime = now

            x = position.x
            y = position.y
            z = position.z
            latestAttitude = currentAttitude

            if !isBaselineSet {
                baselineAttitude = latestAttitude
                isBaselineSet = true
            }

            let relative = simd_normalize(simd_mul(simd_inverse(baselineAttitude), latestAttitude))
            let clampedW = max(-1.0, min(1.0, abs(relative.real)))
            let angleRadians = 2.0 * acos(clampedW)
            raiseAngleDegrees = Float(angleRadians * 180.0 / .pi)

            if isHandRaised {
                if raiseAngleDegrees < raiseExitThresholdDegrees {
                    isHandRaised = false
                }
            } else if raiseAngleDegrees > raiseEnterThresholdDegrees {
                isHandRaised = true
            }

            guard now - lastSendTime >= sendInterval else { return }
            lastSendTime = now

            let packet = PosePacket(
                deviceID: deviceID,
                timestamp: now,
                x: position.x,
                y: position.y,
                z: position.z,
                qx: Float(quaternion.x),
                qy: Float(quaternion.y),
                qz: Float(quaternion.z),
                qw: Float(quaternion.w),
                raiseAngleDegrees: raiseAngleDegrees,
                isHandRaised: isHandRaised
            )
            sender.send(packet)
            packetCount += 1
        }
    }
}
