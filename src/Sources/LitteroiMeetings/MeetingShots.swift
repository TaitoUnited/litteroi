import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// A moment of the screen video that goes into the meeting's PDF under the transcript line it
/// falls on, such as a view of the app while the meeting talks about it. The skill lists them in
/// `kuvat.txt`, one a line: `[00:12:34] Caption`, or `[00:12:34] 0,0.08,0.78,0.85 Caption` to
/// keep only that part of the screen, given as left, top, width and height in shares of it.
public struct MeetingShot: Equatable {
    public var second: Int
    public var crop: CGRect?
    public var caption: String

    public init(second: Int, crop: CGRect? = nil, caption: String = "") {
        self.second = second
        self.crop = crop
        self.caption = caption
    }

    public var time: String {
        String(format: "%02d:%02d:%02d", second / 3600, second / 60 % 60, second % 60)
    }

    public static func parse(_ text: String) -> [MeetingShot] {
        text.split(separator: "\n").compactMap { line in
            guard let match = line.wholeMatch(of: #/(?:- )?\[(\d\d):(\d\d):(\d\d)\](?: +(\d*\.?\d+),(\d*\.?\d+),(\d*\.?\d+),(\d*\.?\d+))? *(.*)/#),
                  let hours = Int(match.1), let minutes = Int(match.2), let seconds = Int(match.3)
            else { return nil }
            var crop: CGRect?
            if let x = match.4.flatMap({ Double($0) }), let y = match.5.flatMap({ Double($0) }),
               let width = match.6.flatMap({ Double($0) }), let height = match.7.flatMap({ Double($0) }) {
                crop = CGRect(x: x, y: y, width: width, height: height)
                    .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return MeetingShot(second: hours * 3600 + minutes * 60 + seconds, crop: crop, caption: String(match.8))
        }
        .sorted { $0.second < $1.second }
    }

    /// From a command line: `00:12:34`, or `00:12:34@0,0.08,0.78,0.85` with a crop.
    public static func argument(_ text: String) -> MeetingShot? {
        let parts = text.split(separator: "@", maxSplits: 1).map(String.init)
        guard let time = parts.first else { return nil }
        return parse("[\(time)]" + (parts.count > 1 ? " \(parts[1])" : "")).first
    }
}

extension MeetingFolder {
    /// The screenshots the skill picked for the PDF.
    public var shotList: URL { url.appending(path: "kuvat.txt") }
    /// The frames `litteroi-cli shot` saved for the skill to look at, deleted with the videos.
    public var shotFolder: URL { url.appending(path: "kuvat") }

    public var shots: [MeetingShot] {
        MeetingShot.parse((try? String(contentsOf: shotList, encoding: .utf8)) ?? "")
    }

    /// The frame on screen at the shot's second, cropped, as JPEG at most 1800 pixels wide; nil
    /// when no screen video covers that second or the one that does cannot be read.
    public func frame(_ shot: MeetingShot) async -> Data? {
        for screen in screens.reversed() where MeetingFolder.start(of: screen) <= shot.second {
            let asset = AVURLAsset(url: screen)
            guard let duration = try? await asset.load(.duration).seconds else { continue }
            let offset = Double(shot.second - MeetingFolder.start(of: screen))
            guard offset < duration else { continue }
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = CMTime(seconds: 1, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
            guard var image = try? await generator.image(at: CMTime(seconds: offset, preferredTimescale: 600)).image
            else { continue }
            if let crop = shot.crop {
                let width = CGFloat(image.width), height = CGFloat(image.height)
                let pixels = CGRect(x: crop.minX * width, y: crop.minY * height,
                                    width: crop.width * width, height: crop.height * height).integral
                guard let cropped = image.cropping(to: pixels) else { continue }
                image = cropped
            }
            return Self.jpeg(image, maxWidth: 1800)
        }
        return nil
    }

    static func jpeg(_ image: CGImage, maxWidth: Int) -> Data? {
        var image = image
        if image.width > maxWidth {
            let height = Int((Double(image.height) * Double(maxWidth) / Double(image.width)).rounded())
            guard let context = CGContext(data: nil, width: maxWidth, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: maxWidth, height: height))
            guard let scaled = context.makeImage() else { return nil }
            image = scaled
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
