import SwiftUI

struct SegmentedObject: Identifiable, Equatable {
    let id = UUID()
    let label: String
    let confidence: Float
    let boundingBox: CGRect
    let maskPath: Path
}
