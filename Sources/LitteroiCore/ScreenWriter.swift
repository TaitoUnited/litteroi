import AVFoundation

/// Writes one display's frames as H.265 into a QuickTime movie. A movie gets its index only when
/// it is finished, and without one it cannot be opened, so the movie is written in fragments that
/// each carry their own, and a recording cut off by a crash keeps all but its last seconds. A
/// fragment goes to disk when a later frame arrives, so a still screen's frame is repeated.
public final class ScreenWriter {
    public static let fragmentInterval: TimeInterval = 5
    public static let repeatInterval: TimeInterval = 2

    private let url: URL
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var started = false
    private var last: (image: CVPixelBuffer, time: CMTime)?
    private let origin: CMTime?

    /// `origin` is the host time of the meeting second the movie is named for. Its first frame
    /// comes seconds after that, once ScreenCaptureKit has started, so the movie starts at
    /// `origin` with a black frame, which a browser plays where it may skip an empty edit, and
    /// each frame plays at the second it was shown.
    public init(url: URL, width: Int, height: Int, origin: CMTime? = nil) throws {
        self.url = url
        self.origin = origin
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieFragmentInterval = CMTime(seconds: Self.fragmentInterval, preferredTimescale: 600)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = true
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
    }

    /// A frame timed at or before the one before it, as one captured just before a repeat and
    /// delivered after it, is written right after that one: the writer fails on a step back.
    public func append(_ image: CVPixelBuffer, at time: CMTime) {
        var time = time
        if let last {
            time = CMTimeMaximum(time, last.time + CMTime(value: 1, timescale: 600))
        }
        if !started {
            guard writer.startWriting() else { return }
            let start = origin.map { CMTimeMinimum($0, time) } ?? time
            writer.startSession(atSourceTime: start)
            started = true
            if start < time, let black = Self.black(like: image) {
                adaptor.append(black, withPresentationTime: start)
            }
        }
        if input.isReadyForMoreMediaData, adaptor.append(image, withPresentationTime: time) {
            last = (image, time)
        }
    }

    static func black(like image: CVPixelBuffer) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let format = CVPixelBufferGetPixelFormatType(image)
        CVPixelBufferCreate(nil, CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image), format,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard CVPixelBufferIsPlanar(buffer) else {
            memset(CVPixelBufferGetBaseAddress(buffer), 0, CVPixelBufferGetDataSize(buffer))
            return buffer
        }
        for plane in 0..<CVPixelBufferGetPlaneCount(buffer) {
            let luma: Int32 = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange ? 0 : 16
            memset(CVPixelBufferGetBaseAddressOfPlane(buffer, plane), plane == 0 ? luma : 128,
                   CVPixelBufferGetBytesPerRowOfPlane(buffer, plane) * CVPixelBufferGetHeightOfPlane(buffer, plane))
        }
        return buffer
    }

    /// Writes the last frame again once it is `repeatInterval` old.
    public func repeatLast(at time: CMTime) {
        guard let last, (time - last.time).seconds >= Self.repeatInterval else { return }
        append(last.image, at: time)
    }

    /// The last frame lasts until `end`. A video without a frame is deleted.
    public func finish(at end: CMTime) async {
        guard let last else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            return
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTimeMaximum(last.time, end))
        await writer.finishWriting()
    }
}
