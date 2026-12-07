import CoreVideo

extension ScreenSpeakers.Colour {
    /// A darker colour of the same hue.
    func isShade(of other: ScreenSpeakers.Colour) -> Bool {
        max(red, green, blue) - min(red, green, blue) >= 30 && light < other.light && ScreenSpeakers.order(self) == ScreenSpeakers.order(other)
    }
}

extension ScreenSpeakers {
    /// Meet's level meter in a frame: a disc of a light tint in a tile's top right corner that
    /// holds three dark marks, dots while the tile is quiet and bars while it sends sound.
    struct Meter: Equatable {
        var left: Int
        var top: Int
        var right: Int
        var bottom: Int
        /// How many rows the marks span.
        var rise: Int

        var width: Int { right - left + 1 }
        /// Dots span under a fifth of the disc's width and the lowest bars over a quarter.
        var sounding: Bool { rise * 4 > width }
    }

    /// The strongest and the weakest of a colour's red, green and blue.
    static func order(_ colour: Colour) -> (Int, Int) {
        let strongest = colour.red >= colour.green && colour.red >= colour.blue ? 0 : colour.green >= colour.blue ? 1 : 2
        let weakest = colour.red <= colour.green && colour.red <= colour.blue ? 0 : colour.green <= colour.blue ? 1 : 2
        return (strongest, weakest)
    }

    /// A locked frame's pixels.
    struct Pixels {
        let base: UnsafePointer<UInt8>
        let rowBytes: Int
        let width: Int
        let height: Int

        func colour(_ x: Int, _ y: Int) -> Colour { Colour(base + y * rowBytes + x * 4) }
    }

    static func withPixels<Result>(of frame: CVPixelBuffer, _ body: (Pixels) throws -> Result) rethrows -> Result? {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        guard let address = CVPixelBufferGetBaseAddress(frame) else { return nil }
        return try body(Pixels(base: address.assumingMemoryBound(to: UInt8.self), rowBytes: CVPixelBufferGetBytesPerRow(frame),
                               width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame)))
    }

    static let meterWidths = 16...44

    /// Discs of one light tint, 16 to 44 pixels across, with dark marks inside.
    static func meters(in frame: CVPixelBuffer) -> [Meter] {
        withPixels(of: frame) { meters(in: $0) } ?? []
    }

    static func meters(in pixels: Pixels) -> [Meter] {
        /// Runs of one tint, five pixels or longer, that touch from row to row. `above` is what
        /// the blob covered of the row before `row`, and `now` of `row` itself.
        struct Blob {
            var box: Outline
            var filled: Int
            var colour: Colour
            var round = true
            var row: Int
            var above = 0...0
            var now: ClosedRange<Int>
        }
        var open: [Blob] = []
        var closed: [Blob] = []
        for y in 0..<pixels.height {
            for index in open.indices.reversed() where open[index].row < y - 1 {
                closed.append(open.remove(at: index))
            }
            var x = 0
            while x < pixels.width {
                let first = pixels.colour(x, y)
                guard first.isTint else {
                    x += 1
                    continue
                }
                let left = x
                var right = x, gap = 0
                x += 1
                // A mark inside the disc is a dark shade of its tint. The tile's picture between
                // the disc and an outline's corner beside it is not, and ends the run.
                while x < pixels.width, gap <= meterWidths.upperBound * 3 / 4 {
                    let next = pixels.colour(x, y)
                    if next.isTint, next.near(first) {
                        right = x
                        gap = 0
                    } else if next.isShade(of: first) {
                        gap += 1
                    } else {
                        break
                    }
                    x += 1
                }
                x = right + 1
                guard right - left >= 4 else { continue }
                let fits = right - left < meterWidths.upperBound
                if let index = open.firstIndex(where: {
                    ($0.row == y ? $0.above : $0.now).overlaps(left...right) && $0.row >= y - 1 && $0.colour.near(first)
                        && ($0.row == y - 1 || $0.box.top < y)
                }) {
                    if open[index].row < y {
                        open[index].above = open[index].now
                        open[index].now = left...right
                        open[index].row = y
                    } else {
                        open[index].now = open[index].now.lowerBound...right
                    }
                    open[index].box.bottom = y
                    open[index].box.left = min(open[index].box.left, left)
                    open[index].box.right = max(open[index].box.right, right)
                    open[index].filled += right - left + 1
                    if !fits { open[index].round = false }
                } else if fits {
                    open.append(Blob(box: Outline(left: left, top: y, right: right, bottom: y), filled: right - left + 1,
                                     colour: first, row: y, now: left...right))
                }
            }
        }
        closed += open
        return closed.compactMap { blob in
            let box = blob.box
            let width = box.right - box.left + 1, height = box.bottom - box.top + 1
            guard blob.round, meterWidths.contains(width), meterWidths.contains(height), abs(width - height) <= max(3, width / 6),
                  blob.filled * 100 >= width * height * 62, blob.filled * 100 <= width * height * 92
            else { return nil }
            // The box's corners lie outside the disc, on the tile's picture, which may be dark too.
            let reach = width * width * 4 / 25
            var first: Int?, last = 0, marks = 0
            for y in box.top...box.bottom {
                var row = 0
                for x in box.left...box.right where pixels.colour(x, y).light * 2 <= blob.colour.light {
                    let across = 2 * x - box.left - box.right, down = 2 * y - box.top - box.bottom
                    if across * across + down * down <= reach * 4 { row += 1 }
                }
                guard row >= 2 else { continue }
                marks += row
                if first == nil { first = y }
                last = y
            }
            guard let first, marks >= 6, marks * 100 <= width * height * 35 else { return nil }
            return Meter(left: box.left, top: box.top, right: box.right, bottom: box.bottom, rise: last - first + 1)
        }
    }

    /// Where the call has outlined tiles so far. A meter has no name of its own, and the picture
    /// around it does not show where its tile ends: a shared screen can show a second, smaller
    /// call whose tiles lie three pixels apart. So a meter counts only in the top right corner of
    /// a tile the call has outlined, in that frame or before it.
    struct OutlinedTiles {
        /// The latest first. A tile outlined where an earlier one lay replaces it, since the
        /// call's tiles never overlap and the earlier one is from another layout.
        private(set) var tiles: [Outline] = []

        /// The outlines of one frame that had a name to read. One that lies inside a larger one of
        /// them is left out: it has the same name in its corner and would replace the tile.
        mutating func add(_ outlines: [Outline]) {
            for outline in outlines where !outlines.contains(where: { $0.holds(outline) }) {
                tiles.removeAll {
                    $0.left < outline.right && outline.left < $0.right && $0.top < outline.bottom && outline.top < $0.bottom
                }
                tiles.insert(outline, at: 0)
            }
            if tiles.count > 32 { tiles.removeLast(tiles.count - 32) }
        }

        /// An outline's top and bottom lines end where the tile's corners start to round, and
        /// the meter sits half its width below the top line and about as far from the tile's side.
        func tile(of meter: Meter) -> Outline? {
            let size = meter.width
            return tiles.first {
                abs($0.top - (meter.top - size / 2)) <= size / 2 && abs($0.right - meter.right) <= size
            }
        }
    }
}

extension ScreenSpeakers.Outline {
    /// Whether a smaller box lies inside this one, give or take the 10 px by which the ends of one
    /// tile's lines move from frame to frame.
    func holds(_ other: Self) -> Bool {
        other.left >= left - 10 && other.right <= right + 10 && other.top >= top - 10 && other.bottom <= bottom + 10
            && (other.right - other.left) * (other.bottom - other.top) < (right - left) * (bottom - top)
    }
}
