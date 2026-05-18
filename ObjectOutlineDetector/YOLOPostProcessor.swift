import CoreGraphics
import CoreML
import SwiftUI

struct YOLOSegPostProcessor {
    static let cocoLabels = [
        "person", "bicycle", "car", "motorcycle", "airplane", "bus", "train", "truck", "boat", "traffic light",
        "fire hydrant", "stop sign", "parking meter", "bench", "bird", "cat", "dog", "horse", "sheep", "cow",
        "elephant", "bear", "zebra", "giraffe", "backpack", "umbrella", "handbag", "tie", "suitcase", "frisbee",
        "skis", "snowboard", "sports ball", "kite", "baseball bat", "baseball glove", "skateboard", "surfboard", "tennis racket", "bottle",
        "wine glass", "cup", "fork", "knife", "spoon", "bowl", "banana", "apple", "sandwich", "orange",
        "broccoli", "carrot", "hot dog", "pizza", "donut", "cake", "chair", "couch", "potted plant", "bed",
        "dining table", "toilet", "tv", "laptop", "mouse", "remote", "keyboard", "cell phone", "microwave", "oven",
        "toaster", "sink", "refrigerator", "book", "clock", "vase", "scissors", "teddy bear", "hair drier", "toothbrush"
    ]

    func decode(arrays: [MLMultiArray], confidenceThreshold: Float = 0.25, iouThreshold: Float = 0.50) -> [SegmentedObject] {
        guard arrays.count >= 2 else { return [] }
        let pred = arrays.first { $0.shape.map(\ .intValue).contains(116) } ?? arrays[0]
        let proto = arrays.first { $0.shape.map(\ .intValue).contains(160) && $0.shape.map(\ .intValue).contains(32) } ?? arrays[1]

        let detections = decodePredictions(pred, confidenceThreshold: confidenceThreshold)
        let kept = nonMaxSuppression(detections, iouThreshold: iouThreshold).prefix(12)
        return kept.compactMap { makeSegmentedObject($0, proto: proto) }
    }

    private struct RawDetection {
        let label: String
        let confidence: Float
        let box: CGRect // top-left normalized in 640 square coordinate
        let coeffs: [Float]
    }

    private func decodePredictions(_ array: MLMultiArray, confidenceThreshold: Float) -> [RawDetection] {
        let squeezed = array.shape.map(\ .intValue).filter { $0 != 1 }
        guard squeezed.count == 2 else { return [] }
        let a = squeezed[0], b = squeezed[1]
        let attrs: Int
        let count: Int
        let transposed: Bool
        if a <= 200 && b > a {
            attrs = a; count = b; transposed = false
        } else {
            attrs = b; count = a; transposed = true
        }
        guard attrs >= 116 else { return [] }

        var result: [RawDetection] = []
        for i in 0..<count {
            let cx = value(array, index: i, attr: 0, count: count, attrs: attrs, transposed: transposed)
            let cy = value(array, index: i, attr: 1, count: count, attrs: attrs, transposed: transposed)
            let w = value(array, index: i, attr: 2, count: count, attrs: attrs, transposed: transposed)
            let h = value(array, index: i, attr: 3, count: count, attrs: attrs, transposed: transposed)

            var bestClass = 0
            var bestScore: Float = 0
            for c in 0..<Self.cocoLabels.count {
                let score = value(array, index: i, attr: 4 + c, count: count, attrs: attrs, transposed: transposed)
                if score > bestScore {
                    bestScore = score
                    bestClass = c
                }
            }
            guard bestScore >= confidenceThreshold else { continue }

            var coeffs: [Float] = []
            coeffs.reserveCapacity(32)
            for m in 0..<32 {
                coeffs.append(value(array, index: i, attr: 84 + m, count: count, attrs: attrs, transposed: transposed))
            }

            let rect = CGRect(x: CGFloat((cx - w / 2) / 640).clamped01,
                              y: CGFloat((cy - h / 2) / 640).clamped01,
                              width: CGFloat(w / 640).clamped01,
                              height: CGFloat(h / 640).clamped01)
            result.append(RawDetection(label: Self.cocoLabels[bestClass], confidence: bestScore, box: rect, coeffs: coeffs))
        }
        return result
    }

    private func makeSegmentedObject(_ detection: RawDetection, proto: MLMultiArray) -> SegmentedObject? {
        let grid = 160
        var alpha = [UInt8](repeating: 0, count: grid * grid)

        for y in 0..<grid {
            for x in 0..<grid {
                let nx = (CGFloat(x) + 0.5) / CGFloat(grid)
                let ny = (CGFloat(y) + 0.5) / CGFloat(grid)
                guard detection.box.insetBy(dx: -0.015, dy: -0.015).contains(CGPoint(x: nx, y: ny)) else { continue }

                var sum: Float = 0
                for c in 0..<32 {
                    let idx = c * grid * grid + y * grid + x
                    sum += detection.coeffs[c] * proto[idx].floatValue
                }
                let prob = sigmoid(sum)
                alpha[y * grid + x] = prob > 0.50 ? 255 : 0
            }
        }

        let path = maskToPath(mask: alpha, width: grid, height: grid)
        guard !path.isEmpty else { return nil }
        return SegmentedObject(label: detection.label, confidence: detection.confidence, boundingBox: detection.box, maskPath: path)
    }

    private func maskToPath(mask: [UInt8], width: Int, height: Int) -> Path {
        var path = Path()
        let step: CGFloat = 1 / CGFloat(width)
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) where mask[y * width + x] > 0 {
                let edge = mask[(y - 1) * width + x] == 0 || mask[(y + 1) * width + x] == 0 || mask[y * width + x - 1] == 0 || mask[y * width + x + 1] == 0
                guard edge else { continue }
                let rect = CGRect(x: CGFloat(x) * step, y: CGFloat(y) * step, width: step * 1.2, height: step * 1.2)
                path.addEllipse(in: rect)
            }
        }
        return path
    }

    private func value(_ array: MLMultiArray, index: Int, attr: Int, count: Int, attrs: Int, transposed: Bool) -> Float {
        let linearIndex = transposed ? index * attrs + attr : attr * count + index
        return array[linearIndex].floatValue
    }

    private func nonMaxSuppression(_ detections: [RawDetection], iouThreshold: Float) -> [RawDetection] {
        var sorted = detections.sorted { $0.confidence > $1.confidence }
        var result: [RawDetection] = []
        while let best = sorted.first {
            result.append(best)
            sorted.removeFirst()
            sorted.removeAll { iou(best.box, $0.box) > CGFloat(iouThreshold) }
        }
        return result
    }

    private func iou(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        guard !intersection.isNull else { return 0 }
        let ia = intersection.width * intersection.height
        let ua = a.width * a.height + b.width * b.height - ia
        return ua > 0 ? ia / ua : 0
    }

    private func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
}

private extension CGFloat {
    var clamped01: CGFloat { Swift.min(Swift.max(self, 0), 1) }
}
