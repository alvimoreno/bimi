import SwiftUI
import AVFoundation
import PhotosUI
import ARKit
import UIKit

struct MainCameraView: View {
    @ObservedObject private var dataManager = DataManager.shared
    @StateObject private var cameraService = CameraService()
    @StateObject private var depthManager = DepthManager()
    
    // One-sheet rule: drive all presentations from a single sheet state
    @State private var activeSheet: ActiveSheet?

    @State private var selectedImage: UIImage?

    // Flash state (works for both pipelines: AVCapture flash & LiDAR torch)
    @State private var isFlashOn = false

    // Helper: does this device support LiDAR scene depth?
    private var supportsSceneDepth: Bool {
        ARWorldTrackingConfiguration.isSupported &&
        ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
    }

    var body: some View {
        ZStack {
            // Background: camera preview
            if supportsSceneDepth {
                ARCameraView(depthManager: depthManager)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .edgesIgnoringSafeArea(.all)
            } else {
                CameraPreview(session: cameraService.session)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .edgesIgnoringSafeArea(.all)
            }

            // Overlay controls
            VStack {
                // Top bar: flash toggle
                HStack {
                    Spacer()
                    Button(action: toggleFlash) {
                        Image(systemName: isFlashOn ? "bolt.fill" : "bolt.slash")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(isFlashOn ? .yellow : .white)
                            .padding(8)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    .padding(.top, 16)
                    .padding(.trailing, 16)
                }

                Spacer()

                // Optional: show LiDAR distance
                if supportsSceneDepth, let d = depthManager.distanceToCenter {
                    Text(String(format: "Distance: %.2f m", d))
                        .font(.caption)
                        .padding(8)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        .padding(.bottom, 4)
                }

                // Capture Button
                Button(action: captureTapped) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.2))
                            .frame(width: 86, height: 86)
                        Circle()
                            .stroke(Color.white, lineWidth: 4)
                            .frame(width: 78, height: 78)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 70, height: 70)
                    }
                }
                .disabled(!supportsSceneDepth && !cameraService.isReadyToCapture)
                .padding(.bottom, 18)

                // Pick from Gallery
                Button(action: pickFromGalleryTapped) {
                    HStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 18, weight: .semibold))
                        Text("Pick from gallery")
                            .font(.headline)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 24)
            .zIndex(1)
        }
        .onAppear {
            // Reset UI state
            isFlashOn = false

            // IMPORTANT: do NOT touch DepthManager torch on non-LiDAR devices.
            if supportsSceneDepth {
                depthManager.setTorch(enabled: false)
            } else {
                cameraService.flashMode = .off
            }

            startActivePipeline()
        }
        .onDisappear {
            // Turn off flash/torch when leaving
            if isFlashOn {
                if supportsSceneDepth {
                    depthManager.setTorch(enabled: false)
                } else {
                    cameraService.flashMode = .off
                }
                isFlashOn = false
            }

            stopActivePipeline()
        }
        .sheet(item: $activeSheet, onDismiss: {
            // If user dismissed (cancel) and we are not moving into MealPreview,
            // restart camera/AR.
            if activeSheet == nil {
                startActivePipeline()
            }
        }) { sheet in
            switch sheet {
            case .imagePicker:
                ImagePicker(selectedImage: $selectedImage)
            case .preview(let photo):
                MealPreviewView(
                    image: photo.image,
                    cameraDistanceMeters: supportsSceneDepth
                        ? depthManager.distanceToCenter.map(Double.init)
                        : nil,
                    cameraFOVDegrees: cameraService.fovDegrees
                )
            }
        }
        .onChange(of: selectedImage) { newImage in
            guard let newImage else { return }

            // Downscale for performance – keeps original aspect
            let scaled = newImage.resize(toWidth: 1024)

            // Stop camera/AR while preview is up
            stopActivePipeline()

            // Clear selection so future picks trigger again
            selectedImage = nil

            // Present preview (single-sheet)
            activeSheet = .preview(PreviewPhoto(image: scaled))
        }
    }

    // MARK: - Actions

    private func startActivePipeline() {
        if supportsSceneDepth {
            depthManager.start()
        } else {
            cameraService.start()
        }
    }

    private func stopActivePipeline() {
        if supportsSceneDepth {
            depthManager.stop()
        } else {
            cameraService.stop()
        }
    }

    private func pickFromGalleryTapped() {
        stopActivePipeline()

        // Reset flash UI state (torch/flash will be re-applied when coming back)
        if isFlashOn {
            if supportsSceneDepth {
                depthManager.setTorch(enabled: false)
            } else {
                cameraService.flashMode = .off
            }
            isFlashOn = false
        }

        activeSheet = .imagePicker
    }

    private func toggleFlash() {
        isFlashOn.toggle()
        if supportsSceneDepth {
            depthManager.setTorch(enabled: isFlashOn)
        } else {
            cameraService.flashMode = isFlashOn ? .on : .off
        }
    }

    private func captureTapped() {
        if supportsSceneDepth {
            // LiDAR / ARKit capture
            if let image = depthManager.captureCurrentFrameImage() {
                let scaled = image.resize(toWidth: 1024)

                // Make sure torch is off in preview
                depthManager.setTorch(enabled: false)
                isFlashOn = false

                // Stop AR while preview is visible
                depthManager.stop()

                activeSheet = .preview(PreviewPhoto(image: scaled))
            }
        } else {
            // AVCapture capture
            cameraService.capturePhoto { image in
                guard let image else { return }

                let scaled = image.resize(toWidth: 1024)

                // Reset flash state; physical flash fires per-shot
                cameraService.flashMode = .off
                isFlashOn = false

                // Stop camera while preview is visible
                cameraService.stop()

                activeSheet = .preview(PreviewPhoto(image: scaled))
            }
        }
    }
}

// MARK: - Sheet routing

private enum ActiveSheet: Identifiable, Equatable {
    case imagePicker
    case preview(PreviewPhoto)

    var id: String {
        switch self {
        case .imagePicker: return "imagePicker"
        case .preview(let photo): return "preview-\(photo.id.uuidString)"
        }
    }
}

// MARK: - Camera preview

struct CameraPreview: UIViewRepresentable {
    class CameraPreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: CameraPreviewView, context: Context) {
        uiView.videoPreviewLayer.frame = uiView.bounds
    }
}

// Identifiable wrapper to drive .sheet(item:)
private struct PreviewPhoto: Identifiable, Equatable {
    let id = UUID()
    let image: UIImage

    static func == (lhs: PreviewPhoto, rhs: PreviewPhoto) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Camera service

final class CameraService: ObservableObject {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var photoCaptureProcessors: [PhotoCaptureProcessor] = []

    @Published var isReadyToCapture: Bool = false
    @Published var fovDegrees: Double? = nil

    // Flash mode, controlled from the UI
    @Published var flashMode: AVCaptureDevice.FlashMode = .off

    init() { configure() }

    func start() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            if !session.isRunning {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    guard let self else { return }
                    self.session.startRunning()
                    DispatchQueue.main.async { self.isReadyToCapture = true }
                }
            } else {
                isReadyToCapture = true
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                if granted { self.start() }
            }
        case .denied, .restricted:
            print("❌ Camera access denied or restricted.")
        @unknown default:
            break
        }
    }

    func stop() {
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else { return }
                self.session.stopRunning()
                DispatchQueue.main.async { self.isReadyToCapture = false }
            }
        } else {
            isReadyToCapture = false
        }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                 for: .video,
                                                 position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input),
            session.canAddOutput(output)
        else {
            print("❌ Camera setup failed.")
            session.commitConfiguration()
            return
        }

        session.addInput(input)
        session.addOutput(output)
        
        // Enable high-res capture if supported
        output.isHighResolutionCaptureEnabled = true


        // FOV for Stage 2
        fovDegrees = Double(device.activeFormat.videoFieldOfView)

        session.commitConfiguration()
    }

    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        guard session.isRunning else {
            print("⚠️ Capture requested while session not running")
            completion(nil)
            return
        }

        let settings = AVCapturePhotoSettings()
        
        settings.isHighResolutionPhotoEnabled = output.isHighResolutionCaptureEnabled

        // Apply current flash mode if supported
        if output.supportedFlashModes.contains(flashMode) {
            settings.flashMode = flashMode
        }

        var processor: PhotoCaptureProcessor?
        processor = PhotoCaptureProcessor { [weak self] image in
            DispatchQueue.main.async { completion(image) }
            guard let self, let processor else { return }
            self.photoCaptureProcessors.removeAll { $0 === processor }
        }

        guard let strong = processor else { return }
        photoCaptureProcessors.append(strong)
        output.capturePhoto(with: settings, delegate: strong)
    }

    private final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
        let completion: (UIImage?) -> Void
        init(completion: @escaping (UIImage?) -> Void) { self.completion = completion }

        func photoOutput(_ output: AVCapturePhotoOutput,
                         didFinishProcessingPhoto photo: AVCapturePhoto,
                         error: Error?) {
            if let error = error {
                print("❌ Error processing photo: \(error.localizedDescription)")
            }
            if let data = photo.fileDataRepresentation(),
               let image = UIImage(data: data) {
                completion(image)
            } else {
                completion(nil)
            }
        }
    }
}

// MARK: - PHPicker bridge

struct ImagePicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?
    @Environment(\.presentationMode) var presentationMode

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: ImagePicker

        init(_ parent: ImagePicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.presentationMode.wrappedValue.dismiss()
            guard let provider = results.first?.itemProvider else { return }
            if provider.canLoadObject(ofClass: UIImage.self) {
                provider.loadObject(ofClass: UIImage.self) { image, _ in
                    DispatchQueue.main.async {
                        self.parent.selectedImage = image as? UIImage
                    }
                }
            }
        }
    }
}
