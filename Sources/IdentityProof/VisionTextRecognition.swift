#if os(macOS) && canImport(Vision)
import CoreGraphics
import Vision
import os

extension OCRRecognitionBudget.Cancellation {
    /// Prepare and read the Vision request on this worker only. The
    /// cancellation hook is the only operation that may cross threads.
    public func recognize(_ image: CGImage, languages: [String]?) throws -> [VNRecognizedTextObservation] {
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let ocr = VNRecognizeTextRequest()
        ocr.recognitionLevel = .accurate
        ocr.usesLanguageCorrection = true
        ocr.automaticallyDetectsLanguage = true
        if let languages { ocr.recognitionLanguages = languages }
        let cancellationTarget = OSAllocatedUnfairLock(uncheckedState: ocr)
        try register { cancellationTarget.withLock { $0.cancel() } }
        try handler.perform([ocr])
        try completeRequest()
        return ocr.results ?? []
    }
}
#endif
