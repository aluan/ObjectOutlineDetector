import SwiftUI

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var analyzer = PhotoAnalyzer()

    var body: some View {
        ZStack {
            if let image = camera.capturedImage {
                ResultReviewView(
                    image: image,
                    objects: analyzer.objects,
                    isAnalyzing: analyzer.isAnalyzing,
                    onCancel: retake,
                    onConfirm: saveImage,
                    onRetake: retake
                )
            } else {
                CameraCaptureView(
                    sessionView: CameraPreview(session: camera.session),
                    statusText: camera.statusText,
                    onClose: {},
                    onCapture: camera.capturePhoto,
                    onOpenLibrary: {}
                )
            }
        }
        .preferredColorScheme(.dark)
        .task { await camera.start() }
        .onDisappear { camera.stop() }
        .onChange(of: camera.capturedPixelBuffer) { _, newValue in
            guard let newValue else { return }
            Task { await analyzer.analyze(pixelBuffer: newValue, camera: camera) }
        }
    }

    private func retake() {
        analyzer.reset()
        camera.retake()
    }

    private func saveImage() {
        guard let image = camera.capturedImage else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }
}

private struct CameraCaptureView<SessionView: View>: View {
    let sessionView: SessionView
    let statusText: String
    let onClose: () -> Void
    let onCapture: () -> Void
    let onOpenLibrary: () -> Void

    var body: some View {
        ZStack {
            sessionView
                .ignoresSafeArea()

            LinearGradient(
                colors: [.clear, .black.opacity(0.62)],
                startPoint: .center,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            ViewfinderOverlay()
                .padding(.horizontal, 34)
                .padding(.top, 76)
                .padding(.bottom, 210)

            VStack(spacing: 0) {
                Spacer()

                Text(statusText == "准备拍照" || statusText == "对准物体后拍照" ? "请将食物置于取景框内" : statusText)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
                    .padding(.bottom, 64)

                HStack(alignment: .center) {
                    CircleIconButton(systemName: "xmark", size: 86, iconSize: 30, action: onClose)

                    Spacer()

                    Button(action: onCapture) {
                        ZStack {
                            Circle()
                                .stroke(.white.opacity(0.92), lineWidth: 7)
                                .frame(width: 110, height: 110)

                            Circle()
                                .stroke(.black.opacity(0.42), lineWidth: 4)
                                .frame(width: 92, height: 92)

                            Circle()
                                .fill(
                                    AngularGradient(
                                        colors: [.yellow, .green, .mint, .cyan, .green, .yellow],
                                        center: .center
                                    )
                                )
                                .frame(width: 86, height: 86)
                                .overlay {
                                    Circle()
                                        .fill(.white.opacity(0.16))
                                        .blur(radius: 10)
                                        .offset(x: -16, y: -18)
                                }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("拍照")

                    Spacer()

                    CircleIconButton(systemName: "photo.on.rectangle", size: 86, iconSize: 28, action: onOpenLibrary)
                }
                .padding(.horizontal, 64)
                .padding(.bottom, 42)
            }
        }
    }
}

private struct ResultReviewView: View {
    let image: UIImage
    let objects: [SegmentedObject]
    let isAnalyzing: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let onRetake: () -> Void

    var body: some View {
        ZStack {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .blur(radius: 18)
                .overlay(.black.opacity(0.46))
                .ignoresSafeArea()

            if let object = objects.max(by: { $0.confidence < $1.confidence }) {
                IsolatedObjectView(image: image, object: object)
                    .padding(.horizontal, 4)
            } else if isAnalyzing {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.35)
            }

            VStack {
                Spacer()

                HStack(alignment: .center) {
                    CircleIconButton(systemName: "xmark", size: 86, iconSize: 30, action: onCancel)

                    Spacer()

                    Button(action: onConfirm) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 96, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(color: Color(red: 0.54, green: 0.64, blue: 0.32), radius: 0, x: 0, y: 0)
                            .overlay {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 96, weight: .bold, design: .rounded))
                                    .foregroundStyle(.clear)
                                    .shadow(color: Color(red: 0.54, green: 0.64, blue: 0.32), radius: 0)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("确认")

                    Spacer()

                    CircleIconButton(systemName: "arrow.counterclockwise", size: 86, iconSize: 30, action: onRetake)
                }
                .padding(.horizontal, 64)
                .padding(.bottom, 48)
            }
        }
        .ignoresSafeArea()
    }
}

private struct IsolatedObjectView: View {
    let image: UIImage
    let object: SegmentedObject

    var body: some View {
        GeometryReader { proxy in
            let imageRect = aspectFillRect(aspectRatio: image.size.width / image.size.height, in: proxy.size)
            let outlinePath = transformedPath(object.maskPath, in: imageRect)

            ZStack {
                // 注意：mask 必须和外层 GeometryReader 使用同一个坐标空间。
                // 之前把 mask 加在已裁切/定位的 Image 上，Path 的屏幕坐标会超出 Image 自身坐标，
                // 结果主体图片会被整块裁掉。这里先铺满整个结果页，再用同坐标 Path 裁出主体。
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: imageRect.width, height: imageRect.height)
                    .position(x: imageRect.midX, y: imageRect.midY)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                    .mask {
                        outlinePath
                            .fill(style: FillStyle(eoFill: true))
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    }

                outlinePath
                    .stroke(.white, style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .animation(.easeOut(duration: 0.25), value: object.id)
        }
        .allowsHitTesting(false)
    }

    private func transformedPath(_ path: Path, in rect: CGRect) -> Path {
        var transformed = path
        transformed = transformed.applying(CGAffineTransform(scaleX: rect.width, y: rect.height))
        transformed = transformed.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        return transformed
    }

    private func aspectFillRect(aspectRatio: CGFloat, in size: CGSize) -> CGRect {
        guard aspectRatio > 0, size.width > 0, size.height > 0 else { return .zero }
        let containerRatio = size.width / size.height
        let width: CGFloat
        let height: CGFloat
        if containerRatio > aspectRatio {
            width = size.width
            height = width / aspectRatio
        } else {
            height = size.height
            width = height * aspectRatio
        }
        return CGRect(
            x: (size.width - width) / 2,
            y: (size.height - height) / 2,
            width: width,
            height: height
        )
    }
}

private struct CircleIconButton: View {
    let systemName: String
    let size: CGFloat
    let iconSize: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(.black.opacity(0.36))
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: systemName)
                        .font(.system(size: iconSize, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                }
        }
        .buttonStyle(.plain)
    }
}

@Observable
final class PhotoAnalyzer {
    var objects: [SegmentedObject] = []
    var isAnalyzing = false
    private let detector = Detector()

    func reset() {
        objects = []
        isAnalyzing = false
    }

    @MainActor
    func analyze(pixelBuffer: CVPixelBuffer, camera: CameraManager) async {
        guard detector.isModelLoaded else {
            camera.statusText = "缺少 YOLO 分割模型"
            return
        }

        isAnalyzing = true
        defer { isAnalyzing = false }

        do {
            let detector = self.detector
            let result = try await Task.detached(priority: .userInitiated) {
                try detector.segment(pixelBuffer: pixelBuffer)
            }.value
            objects = result
            camera.statusText = result.isEmpty ? "未识别到物体" : "识别到 \(result.count) 个物体"
        } catch {
            camera.statusText = "分析失败：\(error.localizedDescription)"
        }
    }
}

#Preview {
    ContentView()
}
