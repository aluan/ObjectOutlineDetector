import SwiftUI

struct SegmentationOverlayView: View {
    let objects: [SegmentedObject]
    let imageAspectRatio: CGFloat
    let lineWidth: Double

    var body: some View {
        GeometryReader { proxy in
            let imageRect = aspectFitRect(aspectRatio: imageAspectRatio, in: proxy.size)

            ForEach(objects) { object in
                transformedPath(object.maskPath, in: imageRect)
                    .stroke(color(for: object.label), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                    .shadow(color: color(for: object.label).opacity(0.95), radius: 8)
                    .overlay(alignment: .topLeading) {
                        labelView(object)
                            .position(labelPosition(for: object.boundingBox, in: imageRect))
                    }
                    .modifier(StrokeRevealModifier(id: object.id))
            }
        }
        .allowsHitTesting(false)
        .blendMode(.screen)
    }

    private func transformedPath(_ path: Path, in rect: CGRect) -> Path {
        var transformed = path
        transformed = transformed.applying(CGAffineTransform(scaleX: rect.width, y: rect.height))
        transformed = transformed.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        return transformed
    }

    private func labelView(_ object: SegmentedObject) -> some View {
        Text("\(object.label) \(Int(object.confidence * 100))%")
            .font(.caption.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(color(for: object.label), in: Capsule())
    }

    private func labelPosition(for box: CGRect, in rect: CGRect) -> CGPoint {
        CGPoint(
            x: rect.minX + box.minX * rect.width + 44,
            y: rect.minY + box.minY * rect.height - 10
        )
    }

    private func aspectFitRect(aspectRatio: CGFloat, in size: CGSize) -> CGRect {
        guard aspectRatio > 0, size.width > 0, size.height > 0 else { return .zero }
        let containerRatio = size.width / size.height
        let width: CGFloat
        let height: CGFloat
        if containerRatio > aspectRatio {
            height = size.height
            width = height * aspectRatio
        } else {
            width = size.width
            height = width / aspectRatio
        }
        return CGRect(x: (size.width - width) / 2,
                      y: (size.height - height) / 2,
                      width: width,
                      height: height)
    }

    private func color(for label: String) -> Color {
        let colors: [Color] = [.cyan, .yellow, .red, .mint, .orange, .purple, .pink, .green]
        let index = abs(label.hashValue) % colors.count
        return colors[index]
    }
}

private struct StrokeRevealModifier: ViewModifier {
    let id: UUID
    @State private var opacity: Double = 0
    @State private var scale: CGFloat = 0.98

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .scaleEffect(scale)
            .onAppear { animate() }
            .onChange(of: id) { _, _ in animate() }
    }

    private func animate() {
        opacity = 0
        scale = 0.98
        withAnimation(.easeOut(duration: 0.45)) {
            opacity = 1
            scale = 1
        }
    }
}
