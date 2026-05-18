import CoreGraphics
import CoreImage
import CoreML
import UIKit
import Vision

final class Detector {
    private let model: MLModel?
    private let labels = YOLOSegPostProcessor.cocoLabels
    private let postProcessor = YOLOSegPostProcessor()

    init() {
        if let compiledURL = Bundle.main.url(forResource: "YOLO", withExtension: "mlmodelc") {
            self.model = try? MLModel(contentsOf: compiledURL)
        } else {
            self.model = nil
        }
    }

    var isModelLoaded: Bool { model != nil }

    func segment(pixelBuffer: CVPixelBuffer) throws -> [SegmentedObject] {
        guard let model else { return [] }
        let inputName = model.modelDescription.inputDescriptionsByName.keys.first ?? "image"
        let input = try MLDictionaryFeatureProvider(dictionary: [inputName: MLFeatureValue(pixelBuffer: pixelBuffer)])
        let output = try model.prediction(from: input)

        let arrays = output.featureNames.compactMap { output.featureValue(for: $0)?.multiArrayValue }
        return postProcessor.decode(arrays: arrays)
    }
}
