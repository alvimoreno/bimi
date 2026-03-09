import Foundation
import ARKit
import Combine
import AVFoundation
import UIKit

/// Handles LiDAR-based depth estimation using ARKit and manages torch for LiDAR pipeline.
final class DepthManager: NSObject, ObservableObject {
    /// Distance (meters) from camera to the object at the center of the screen.
    @Published var distanceToCenter: Float? = nil
    @Published var fovDegrees: Double? = nil

    let session = ARSession()

    // Torch control (we use the back wide-angle camera LED)
    private var torchDevice: AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    override init() {
        super.init()
        session.delegate = self
    }

    // MARK: - Public control

    /// Start AR session with scene depth, if supported.
    func start() {
        guard ARWorldTrackingConfiguration.isSupported else {
            print("❌ ARWorldTracking not supported on this device.")
            return
        }

        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        config.planeDetection = []

        // Enable scene depth if LiDAR is supported
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        } else {
            print("⚠️ Scene depth not supported on this device.")
        }

        session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    func stop() {
        session.pause()
        // Always turn torch off when stopping
        setTorch(enabled: false)
    }

    /// Capture a still image from the current AR frame.
    func captureCurrentFrameImage() -> UIImage? {
        guard let frame = session.currentFrame else { return nil }
        let buffer = frame.capturedImage
        return Self.image(from: buffer)
    }

    /// Enable or disable the device torch while using LiDAR pipeline.
    func setTorch(enabled: Bool) {
        guard let device = torchDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if enabled {
                if device.torchMode != .on {
                    try device.setTorchModeOn(level: 1.0)
                }
            } else {
                if device.torchMode != .off {
                    device.torchMode = .off
                }
            }
            device.unlockForConfiguration()
        } catch {
            print("⚠️ Torch configuration failed: \(error)")
        }
    }

    deinit {
        setTorch(enabled: false)
        session.pause()
    }

    // MARK: - Convert CVPixelBuffer -> UIImage

    private static func image(from pixelBuffer: CVPixelBuffer) -> UIImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext(options: nil)
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return UIImage(cgImage: cgImage, scale: UIScreen.main.scale, orientation: .right)
    }
}

// MARK: - ARSessionDelegate

extension DepthManager: ARSessionDelegate {
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Estimate FOV once from camera intrinsics
        if fovDegrees == nil {
            let intrinsics = frame.camera.intrinsics
            let fx = intrinsics[0, 0]
            let fy = intrinsics[1, 1]
            let width = Float(frame.camera.imageResolution.width)
            let height = Float(frame.camera.imageResolution.height)

            let fovX = 2 * atan(width / (2 * fx))
            let fovY = 2 * atan(height / (2 * fy))
            let fovRad = max(fovX, fovY)
            fovDegrees = Double(fovRad * 180.0 / .pi)
        }

        guard let sceneDepth = frame.sceneDepth else {
            DispatchQueue.main.async {
                self.distanceToCenter = nil
            }
            return
        }

        let depthMap = sceneDepth.depthMap
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }

        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        let centerX = width / 2
        let centerY = height / 2

        let rowBytes = CVPixelBufferGetBytesPerRow(depthMap)
        guard let baseAddress = CVPixelBufferGetBaseAddress(depthMap) else { return }

        let ptr = baseAddress.assumingMemoryBound(to: Float32.self)
        let floatsPerRow = rowBytes / MemoryLayout<Float32>.size
        let index = centerY * floatsPerRow + centerX

        let depthMeters = ptr[index]
        let validDepth: Float? = depthMeters.isFinite && depthMeters > 0 ? depthMeters : nil

        DispatchQueue.main.async {
            self.distanceToCenter = validDepth
        }
    }
}
