import SwiftUI

struct ViewfinderOverlay: View {
    var body: some View {
        GeometryReader { geometry in
            let frame = CGRect(origin: .zero, size: geometry.size)
            let cornerLength: CGFloat = min(86, min(frame.width, frame.height) * 0.14)
            let inset: CGFloat = 4

            Path { path in
                // Top-left
                path.move(to: CGPoint(x: frame.minX + inset, y: frame.minY + inset + cornerLength))
                path.addLine(to: CGPoint(x: frame.minX + inset, y: frame.minY + inset + 18))
                path.addQuadCurve(
                    to: CGPoint(x: frame.minX + inset + 18, y: frame.minY + inset),
                    control: CGPoint(x: frame.minX + inset, y: frame.minY + inset)
                )
                path.addLine(to: CGPoint(x: frame.minX + inset + cornerLength, y: frame.minY + inset))

                // Top-right
                path.move(to: CGPoint(x: frame.maxX - inset - cornerLength, y: frame.minY + inset))
                path.addLine(to: CGPoint(x: frame.maxX - inset - 18, y: frame.minY + inset))
                path.addQuadCurve(
                    to: CGPoint(x: frame.maxX - inset, y: frame.minY + inset + 18),
                    control: CGPoint(x: frame.maxX - inset, y: frame.minY + inset)
                )
                path.addLine(to: CGPoint(x: frame.maxX - inset, y: frame.minY + inset + cornerLength))

                // Bottom-right
                path.move(to: CGPoint(x: frame.maxX - inset, y: frame.maxY - inset - cornerLength))
                path.addLine(to: CGPoint(x: frame.maxX - inset, y: frame.maxY - inset - 18))
                path.addQuadCurve(
                    to: CGPoint(x: frame.maxX - inset - 18, y: frame.maxY - inset),
                    control: CGPoint(x: frame.maxX - inset, y: frame.maxY - inset)
                )
                path.addLine(to: CGPoint(x: frame.maxX - inset - cornerLength, y: frame.maxY - inset))

                // Bottom-left
                path.move(to: CGPoint(x: frame.minX + inset + cornerLength, y: frame.maxY - inset))
                path.addLine(to: CGPoint(x: frame.minX + inset + 18, y: frame.maxY - inset))
                path.addQuadCurve(
                    to: CGPoint(x: frame.minX + inset, y: frame.maxY - inset - 18),
                    control: CGPoint(x: frame.minX + inset, y: frame.maxY - inset)
                )
                path.addLine(to: CGPoint(x: frame.minX + inset, y: frame.maxY - inset - cornerLength))
            }
            .stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            .shadow(color: .black.opacity(0.24), radius: 3, y: 1)
        }
        .allowsHitTesting(false)
    }
}
