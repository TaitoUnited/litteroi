import AppKit
import AVFoundation
import Testing
@testable import LitteroiCore
@testable import LitteroiMeetings

/// A dark screen with one tile per name, each name in white in its tile's bottom left corner as
/// Meet prints it, and Meet's outline above and below the tile of `speaking`, or with `filled`
/// that tile in the outline's colour all over, as a highlighted cell is. A tile named in `meters`
/// has Meet's level meter in its top right corner, with bars that tall, or dots for 0.
private func screen(tiles: [String], speaking: String?, filled: Bool = false, meters: [String: Int] = [:]) -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
    CVPixelBufferLockBaseAddress(buffer!, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer!, []) }
    let context = CGContext(
        data: CVPixelBufferGetBaseAddress(buffer!), width: 640, height: 360, bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer!), space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )!
    context.setFillColor(CGColor(srgbRed: 0.13, green: 0.13, blue: 0.14, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    defer { NSGraphicsContext.current = nil }
    for (index, name) in tiles.enumerated() {
        // Core Graphics counts rows from the bottom: the tile covers rows 40...301 from the top.
        let tile = CGRect(x: 20 + 310 * index, y: 58, width: 290, height: 262)
        let outline = CGColor(srgbRed: 0.706, green: 0.8, blue: 0.984, alpha: 1)
        context.setFillColor(name == speaking && filled ? outline : CGColor(srgbRed: 0.24, green: 0.25, blue: 0.26, alpha: 1))
        context.fill(tile)
        if name == speaking {
            context.setFillColor(outline)
            context.fill(CGRect(x: tile.minX, y: tile.maxY - 2, width: tile.width, height: 2))
            context.fill(CGRect(x: tile.minX, y: tile.minY, width: tile.width, height: 2))
        }
        NSAttributedString(string: name, attributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: NSColor.white,
        ]).draw(at: CGPoint(x: tile.minX + 12, y: tile.minY + 14))
        if let bars = meters[name] {
            // The disc covers columns 251...276 of the tile and rows 54...79 from the top.
            let disc = CGRect(x: tile.maxX - 39, y: tile.maxY - 40, width: 26, height: 26)
            context.setFillColor(CGColor(srgbRed: 0.69, green: 0.773, blue: 0.949, alpha: 1))
            context.fillEllipse(in: disc)
            context.setFillColor(CGColor(srgbRed: 0.063, green: 0.149, blue: 0.384, alpha: 1))
            for (mark, height) in [bars / 2, bars, bars / 2].enumerated() {
                let height = CGFloat(max(4, height))
                context.fill(CGRect(x: disc.midX - 9 + CGFloat(mark) * 7, y: disc.midY - height / 2, width: 4, height: height))
            }
        }
    }
    return buffer!
}

@Test func findsALevelMeterAndWhetherItShowsSound() {
    let tiles = ["Clara Reichert", "Emma Hammer"]
    #expect(ScreenSpeakers.meters(in: screen(tiles: tiles, speaking: "Emma Hammer")) == [])

    let quiet = ScreenSpeakers.meters(in: screen(tiles: tiles, speaking: nil, meters: ["Emma Hammer": 0]))
    // The disc's first and last row are under five pixels wide and stay out.
    #expect(quiet == [ScreenSpeakers.Meter(left: 581, top: 55, right: 606, bottom: 78, rise: 4)])
    #expect(quiet.first?.sounding == false)

    // The meter of an outlined tile lies beside the outline's own tint.
    let loud = ScreenSpeakers.meters(in: screen(tiles: tiles, speaking: "Emma Hammer", meters: ["Emma Hammer": 16, "Clara Reichert": 8]))
        .sorted { $0.left < $1.left }
    #expect(loud.map(\.left) == [271, 581])
    #expect(loud.map(\.rise) == [8, 16])
    #expect(loud.map(\.sounding) == [true, true])
}

@Test func aMeterBelongsToTheTileOutlinedAroundIt() {
    let meter = ScreenSpeakers.Meter(left: 581, top: 55, right: 606, bottom: 78, rise: 16)
    let tile = ScreenSpeakers.Outline(left: 330, top: 40, right: 619, bottom: 301)
    var outlined = ScreenSpeakers.OutlinedTiles()
    #expect(outlined.tile(of: meter) == nil)
    outlined.add([ScreenSpeakers.Outline(left: 20, top: 40, right: 309, bottom: 301), tile])
    #expect(outlined.tile(of: meter) == tile)

    // Another layout: a tile outlined across both replaces them.
    outlined.add([ScreenSpeakers.Outline(left: 20, top: 20, right: 619, bottom: 340)])
    #expect(outlined.tile(of: meter) == nil)
}

@Test func aBoxInsideAnOutlinedTileDoesNotTakeTheTilesPlace() {
    let meter = ScreenSpeakers.Meter(left: 581, top: 55, right: 606, bottom: 78, rise: 16)
    let tile = ScreenSpeakers.Outline(left: 330, top: 40, right: 619, bottom: 301)
    var outlined = ScreenSpeakers.OutlinedTiles()
    outlined.add([tile, ScreenSpeakers.Outline(left: 324, top: 41, right: 500, bottom: 300)])
    #expect(outlined.tile(of: meter) == tile)
}

@Test func findsTheOutlinedTileAndReadsItsName() throws {
    let tiles = ["Clara Reichert", "Emma Hammer"]
    #expect(ScreenSpeakers.outlines(in: screen(tiles: tiles, speaking: nil)) == [])
    #expect(ScreenSpeakers.outlines(in: screen(tiles: tiles, speaking: "Emma Hammer", filled: true)) == [])

    let frame = screen(tiles: tiles, speaking: "Emma Hammer")
    let outline = ScreenSpeakers.Outline(left: 330, top: 40, right: 619, bottom: 301)
    #expect(ScreenSpeakers.outlines(in: frame) == [outline])

    let names = ScreenSpeakers.TileNames()
    #expect(try names.name(in: outline, of: frame) == "Emma Hammer")
    #expect(try names.name(in: outline, of: frame) == "Emma Hammer")
    #expect(names.recognitions == 1)

    // A layout that keeps the one speaking in the same tile swaps the name inside the outline.
    let swapped = screen(tiles: ["Clara Reichert", "Mitja Karhusaari"], speaking: "Mitja Karhusaari")
    #expect(try names.name(in: outline, of: swapped) == "Mitja Karhusaari")
    #expect(names.recognitions == 2)
}

@Test func readsWhenATileWasOutlinedFromAScreenVideo() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "litteroi-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let meeting = try MeetingFolder.create(in: root)
    #expect(try await ScreenSpeakers.read(meeting) == nil)

    let writer = try ScreenWriter(url: meeting.screen(1, from: 20), width: 640, height: 360)
    let tiles = ["Clara Reichert", "Emma Hammer"]
    for index in 0..<12 {
        writer.append(screen(tiles: tiles, speaking: index < 6 ? "Clara Reichert" : nil),
                      at: CMTime(seconds: 1000 + Double(index) / 2, preferredTimescale: 600))
        usleep(20_000)
    }
    await writer.finish(at: CMTime(seconds: 1006, preferredTimescale: 600))

    let sightings = try #require(try await ScreenSpeakers.read(meeting))
    #expect(sightings.map(\.name) == ["Clara Reichert"])
    #expect(abs(sightings[0].start - 20) < 0.1)
    #expect(abs(sightings[0].end - 23) < 0.1)
}

@Test func timesATileByItsMeterAndOnlyATileWithoutOneByItsOutline() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "litteroi-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let meeting = try MeetingFolder.create(in: root)
    let writer = try ScreenWriter(url: meeting.screen(1, from: 20), width: 640, height: 360)
    let tiles = ["Clara Reichert", "Emma Hammer"]
    // Emma's tile has no meter in the first second. Clara speaks for two seconds, and her outline
    // stays for two more while Emma already speaks.
    let frames = [
        screen(tiles: tiles, speaking: "Emma Hammer"), screen(tiles: tiles, speaking: "Emma Hammer"),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Clara Reichert": 16]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Clara Reichert": 12]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Clara Reichert": 8]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Clara Reichert": 16]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Clara Reichert": 0, "Emma Hammer": 16]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Clara Reichert": 0, "Emma Hammer": 12]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Emma Hammer": 16]),
        screen(tiles: tiles, speaking: "Clara Reichert", meters: ["Emma Hammer": 8]),
        screen(tiles: tiles, speaking: nil), screen(tiles: tiles, speaking: nil),
    ]
    for (index, frame) in frames.enumerated() {
        writer.append(frame, at: CMTime(seconds: 1000 + Double(index) / 2, preferredTimescale: 600))
        usleep(20_000)
    }
    await writer.finish(at: CMTime(seconds: 1006, preferredTimescale: 600))

    let sightings = try #require(try await ScreenSpeakers.read(meeting))
    #expect(sightings.map(\.name) == ["Emma Hammer", "Clara Reichert", "Emma Hammer"])
    #expect(sightings.map(\.meter) == [false, true, true])
    #expect(sightings.map { ($0.start * 2).rounded() / 2 } == [20, 21, 23])
    #expect(sightings.map { ($0.end * 2).rounded() / 2 } == [21, 23, 25])
}

@Test func leavesOutTheOutlineOfATileWhoseMeterShowedSound() {
    func sighting(_ name: String, _ start: TimeInterval, _ end: TimeInterval, meter: Bool = false) -> ScreenSpeakers.Sighting {
        ScreenSpeakers.Sighting(name: name, start: start, end: end, meter: meter)
    }
    // Emma's outline comes three seconds after her meter and outlasts it. Akira's own tile has
    // no meter, and Clara's meter last moved long before her outline.
    let sightings = [
        sighting("Clara Reichert", 0, 2, meter: true), sighting("Emma Hammer", 10, 14, meter: true),
        sighting("Emma Hammer", 13, 17), sighting("Akira Taguchi", 17, 20), sighting("Clara Reichert", 30, 33),
    ]
    #expect(ScreenSpeakers.timedByMeter(sightings) == [sightings[0], sightings[1], sightings[3], sightings[4]])
}

@Test func joinsSightingsAndCountsAMisreadNameWithItsName() {
    func sighting(_ name: String, _ start: TimeInterval, _ end: TimeInterval) -> ScreenSpeakers.Sighting {
        ScreenSpeakers.Sighting(name: name, start: start, end: end)
    }
    #expect(ScreenSpeakers.differences("Emma Hammer", "Emma Hamme") == 1)
    #expect(ScreenSpeakers.differences("Emma Hammer", "Clara Reichert") > 2)
    let sightings = [
        sighting("Emma Hammer", 10, 10.5), sighting("Emma Hamme", 10.5, 12), sighting("Emma Hammer", 12, 13),
        sighting("Clara Reichert", 12, 13), sighting("Emma Hammer", 20, 21),
    ]
    #expect(ScreenSpeakers.joined(sightings, readings: ["Emma Hammer": 3, "Emma Hamme": 1, "Clara Reichert": 1]) == [
        sighting("Emma Hammer", 10, 13), sighting("Clara Reichert", 12, 13), sighting("Emma Hammer", 20, 21),
    ])
    #expect(ScreenSpeakers.joined(sightings).first == sighting("Emma Hammer", 10, 13))

    // A tile's meter and its outline stay apart.
    let meter = ScreenSpeakers.Sighting(name: "Emma Hammer", start: 12.5, end: 14, meter: true)
    #expect(ScreenSpeakers.joined(sightings + [meter]).filter(\.meter) == [meter])
}

@Test func splitsALabelsWordsByTheTileOutlinedMeanwhile() {
    func sighting(_ name: String, _ start: TimeInterval, _ end: TimeInterval) -> ScreenSpeakers.Sighting {
        ScreenSpeakers.Sighting(name: name, start: start, end: end)
    }
    let transcript = Transcript(utterances: [
        Utterance(speaker: "Akira", start: 0, end: 10, text: "Aloitetaan."),
        Utterance(speaker: "Puhuja 1", start: 10, end: 20, text: "Mitäs? Kerron eilisestä.",
                  words: [Word(start: 10, end: 12, text: "Mitäs?"), Word(start: 14, end: 18, text: "Kerron eilisestä.")]),
        Utterance(speaker: "Puhuja 2", start: 20, end: 21, text: "Joo.", words: [Word(start: 20, end: 20.4, text: "Joo.")]),
    ])
    // The outline shows a second late, and the user's own tile says nothing about a call label.
    let report = ScreenSpeakers.report(for: transcript, from: [
        sighting("Akira Taguchi", 1, 12), sighting("Clara Reichert", 11, 17), sighting("Emma Hammer", 17, 19.5),
        sighting("Emma Hammer", 21, 21.2),
    ], fullName: "Akira Taguchi")
    #expect(report == """
    Akira\t10 s\t10 s\tAkira Taguchi 100 %
    Puhuja 1\t6 s\t6 s\tClara Reichert 67 %\tEmma Hammer 33 %
    Puhuja 2\t0 s\t0 s

    00:00:00\tAkira\t10 s\tAkira Taguchi 100 %
    00:00:10\tPuhuja 1\t6 s\tClara Reichert 67 %\tEmma Hammer 33 %

    """)
}

@Test func takesAMeterAsAQuarterSecondLate() {
    let transcript = Transcript(utterances: [
        Utterance(speaker: "Puhuja 1", start: 10, end: 12, text: "Joo, niin on."),
        Utterance(speaker: "Puhuja 2", start: 12, end: 16, text: "Sitten seuraava asia."),
    ])
    // Clara's outline would cover both lines, a second late. Her meter stops with her words.
    let report = ScreenSpeakers.report(for: transcript, from: [
        ScreenSpeakers.Sighting(name: "Clara Reichert", start: 10.25, end: 12.25, meter: true),
        ScreenSpeakers.Sighting(name: "Emma Hammer", start: 12.75, end: 16.25, meter: true),
    ], fullName: "Akira Taguchi")
    #expect(report == """
    Puhuja 1\t2 s\t2 s\tClara Reichert 100 %
    Puhuja 2\t4 s\t4 s\tEmma Hammer 100 %

    00:00:10\tPuhuja 1\t2 s\tClara Reichert 100 %
    00:00:12\tPuhuja 2\t4 s\tEmma Hammer 100 %

    """)
}
