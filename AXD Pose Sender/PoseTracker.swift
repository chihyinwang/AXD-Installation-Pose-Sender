import Foundation
import CoreMotion
import simd
import Combine

enum ArmPoseState: String {
    case neutral = "Neutral"
    case shoot = "Shoot"
    case swing = "Swing"

    var code: Int {
        switch self {
        case .neutral:
            return 0
        case .shoot:
            return 1
        case .swing:
            return 2
        }
    }
}

enum ArmMode: String {
    case left = "Left"
    case right = "Right"

    var code: Int {
        switch self {
        case .left:
            return 0
        case .right:
            return 1
        }
    }
}

@MainActor
final class PoseTracker: ObservableObject {
    @Published var raiseAngleDegrees: Float = 0
    @Published var wristOutDegrees: Float = 0
    @Published var armLiftDegrees: Float = 0
    @Published var armPoseState: ArmPoseState = .neutral
    @Published var armMode: ArmMode = .left

    private let motionManager = CMMotionManager()
    private let motionQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "pose.motion.queue"
        return queue
    }()
    private let sender: UDPPoseSender
    private let deviceID: String

    private var lastSendTime: TimeInterval = 0
    private let sendInterval: TimeInterval = 1.0 / 30.0
    private var latestAttitude = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
    private var baselineAttitude = simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
    private var isBaselineSet = false
    private let shootEnterThresholdDegrees: Float = 60
    private let shootExitThresholdDegrees: Float = 50
    private let swingEnterLiftDegrees: Float = 30
    private let swingExitLiftDegrees: Float = 22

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

        raiseAngleDegrees = 0
        wristOutDegrees = 0
        armLiftDegrees = 0
        armPoseState = .neutral
        lastSendTime = 0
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
        wristOutDegrees = 0
        armLiftDegrees = 0
        armPoseState = .neutral
        print("[pose] recalibrated -> state=\(armPoseState.rawValue)")
    }

    func setArmMode(_ mode: ArmMode) {
        guard armMode != mode else { return }
        armMode = mode
        recalibrateBaseline()
        print("[pose] arm mode -> \(mode.rawValue)")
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

        Task { @MainActor in
            latestAttitude = currentAttitude

            if !isBaselineSet {
                baselineAttitude = latestAttitude
                isBaselineSet = true
            }

            let relative = simd_normalize(simd_mul(simd_inverse(baselineAttitude), latestAttitude))

            let screenNormal = simd_act(relative, SIMD3<Float>(0, 0, 1))
            let armForward = simd_act(relative, SIMD3<Float>(0, 1, 0))

            wristOutDegrees = Float(atan2(-screenNormal.x, screenNormal.z) * 180.0 / .pi)
            armLiftDegrees = Float(asin(clamp(armForward.z, min: -1, max: 1)) * 180.0 / .pi)
            raiseAngleDegrees = armLiftDegrees

            let shootMetric = armMode == .left ? wristOutDegrees : -wristOutDegrees
            let shootEntered = shootMetric >= shootEnterThresholdDegrees
            let shootHeld = shootMetric >= shootExitThresholdDegrees
            let swingEntered = armLiftDegrees >= swingEnterLiftDegrees
            let swingHeld = armLiftDegrees >= swingExitLiftDegrees

            switch armPoseState {
            case .neutral:
                if shootEntered {
                    transitionPoseState(to: .shoot)
                }
            case .shoot:
                if !shootHeld {
                    transitionPoseState(to: .neutral)
                } else if swingEntered {
                    transitionPoseState(to: .swing)
                }
            case .swing:
                if !shootHeld {
                    transitionPoseState(to: .neutral)
                } else if !swingHeld {
                    transitionPoseState(to: .shoot)
                }
            }
            guard now - lastSendTime >= sendInterval else { return }
            lastSendTime = now

            let packet = PosePacket(
                timestamp: now,
                armModeCode: armMode.code,
                armPoseStateCode: armPoseState.code,
                raiseAngleDegrees: raiseAngleDegrees,
                wristOutDegrees: wristOutDegrees
            )
            sender.send(packet)
        }
    }

    private func transitionPoseState(to newState: ArmPoseState) {
        guard newState != armPoseState else { return }
        armPoseState = newState
        print(
            String(
                format: "[pose] state=%@ wristOut=%.1f armLift=%.1f",
                newState.rawValue,
                wristOutDegrees,
                armLiftDegrees
            )
        )
    }

    private func clamp(_ value: Float, min minValue: Float, max maxValue: Float) -> Float {
        max(minValue, min(maxValue, value))
    }
}
