import AVFoundation
import SwiftUI

@MainActor
final class CameraManager: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var capturedImage: UIImage?
    @Published var capturedPixelBuffer: CVPixelBuffer?
    @Published var isRunning = false
    @Published var statusText = "准备拍照"

    private let sessionQueue = DispatchQueue(label: "object-outline.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var configured = false

    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureAndStartIfNeeded() }
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if granted {
                sessionQueue.async { self.configureAndStartIfNeeded() }
            } else {
                statusText = "未授权相机"
            }
        default:
            statusText = "相机不可用或未授权"
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
                Task { @MainActor in
                    self.isRunning = false
                    self.statusText = "已停止"
                }
            }
        }
    }

    func capturePhoto() {
        statusText = "拍照中…"
        let settings = AVCapturePhotoSettings()
        settings.flashMode = .auto
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    func retake() {
        capturedImage = nil
        capturedPixelBuffer = nil
        statusText = "准备拍照"
    }

    private func configureAndStartIfNeeded() {
        if !configured {
            configureSession()
            configured = true
        }
        if !session.isRunning {
            session.startRunning()
            Task { @MainActor in
                self.isRunning = true
                self.statusText = "对准物体后拍照"
            }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else {
            session.commitConfiguration()
            Task { @MainActor in self.statusText = "无法打开后置摄像头" }
            return
        }
        session.addInput(input)

        guard session.canAddOutput(photoOutput) else {
            session.commitConfiguration()
            Task { @MainActor in self.statusText = "无法添加拍照输出" }
            return
        }
        session.addOutput(photoOutput)
        photoOutput.isHighResolutionCaptureEnabled = true

        session.commitConfiguration()
    }
}

extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput,
                                 didFinishProcessingPhoto photo: AVCapturePhoto,
                                 error: Error?) {
        if let error {
            Task { @MainActor in self.statusText = "拍照失败：\(error.localizedDescription)" }
            return
        }

        guard let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            Task { @MainActor in self.statusText = "无法读取照片" }
            return
        }

        // 关键：模型输入是 640×640，显示图也必须使用同一张中心裁剪正方形图，
        // 否则照片宽高比不同的时候，mask/描边会和原图视觉位置错位。
        let normalized = image.normalizedUpOrientation().centerSquareCropped()
        let pixelBuffer = normalized.resizedPixelBuffer(width: 640, height: 640)

        Task { @MainActor in
            self.capturedImage = normalized
            self.capturedPixelBuffer = pixelBuffer
            self.statusText = "分析中…"
        }
    }
}
