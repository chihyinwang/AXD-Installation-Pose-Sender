# iPhone Pose Sender Sample

This sample is a minimal iOS app that:

1. Uses ARKit to get real-time phone position.
2. Shows `x/y/z` and update rate on screen.
3. Sends pose packets via UDP to your Mac on the same LAN.

## Requirements

- iPhone with ARKit support.
- iOS 16+ recommended.
- Xcode 15+ recommended.

## Setup

1. In Xcode, create a new **iOS App** project (SwiftUI, Swift).
2. Copy all `.swift` files from this folder into the new iOS project.
3. In the iOS target's `Info.plist`, add:
   - `NSCameraUsageDescription` = `Need camera for AR tracking`
   - `NSLocalNetworkUsageDescription` = `Need local network for UDP pose streaming`
4. Set your Mac IP in `UDPPoseSender` default host (or via UI field if you add one).
5. Build and run on iPhone device (not Simulator).

## What you should see

- Screen values `x/y/z` update while moving phone.
- Console prints and on-screen status show packet count increasing.

If this works, it proves "position data can be obtained in real time while app runs".

