import Foundation
import PDFKit
import Testing
@testable import LitteroiMeetings

@Test func writesTheTranscriptAsAPDFNamedAfterTheMeeting() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let meeting = MeetingFolder(url: root.appending(path: "2026-11-05-0844"))
    try FileManager.default.createDirectory(at: meeting.url, withIntermediateDirectories: true)
    try "Sisäinen: meks daily\n".write(to: meeting.nameFile, atomically: true, encoding: .utf8)
    try """
    # Muistio 2026-11-05-0844: Sisäinen: meks daily

    ## Puhujat

    - Emma: Emma Hammer.

    ## Tiivistelmä

    Käytiin läpi **testit**.

    """.write(to: meeting.minutes, atomically: true, encoding: .utf8)
    let lines = (1...200).map { "[00:\(String(format: "%02d", $0 / 60)):\(String(format: "%02d", $0 % 60))] **Emma:** Rivi \($0) kertoo jotain." }
    try "# 2026-11-05-0844\n\n\(lines.joined(separator: "\n\n"))\n".write(to: meeting.corrected, atomically: true, encoding: .utf8)

    let speakers = MeetingPDF(meeting: meeting)
    #expect(speakers.fileName == "thu-5-nov-2026-sisainen-meks-daily-transcription.pdf")
    try "daily sis-meks\n".write(to: meeting.shortNameFile, atomically: true, encoding: .utf8)
    #expect(speakers.fileName == "daily-thu-5-nov-2026-sis-meks-transcription.pdf")
    let document = try #require(PDFDocument(data: try speakers.data()))
    let text = try #require(document.string)
    #expect(document.pageCount > 1)
    #expect(text.contains("Litterointi: Sisäinen: meks daily 5.11.2026"))
    #expect(text.contains("Emma: Emma Hammer."))
    #expect(text.contains("00:03:20 Emma: Rivi 200 kertoo jotain."))
    #expect(!text.contains("Tiivistelmä"))

    let whole = try #require(PDFDocument(data: try MeetingPDF(meeting: meeting, withMinutes: true).data())?.string)
    #expect(whole.contains("Käytiin läpi testit."))
}

@Test func readsTheShotListWithAndWithoutACrop() {
    let shots = MeetingShot.parse("""
    [00:12:34] 0,0.08,0.78,0.85 Kampanjan luonti
    - [00:02:05] Sisältölista
    ei kuva
    """)
    #expect(shots == [
        MeetingShot(second: 125, caption: "Sisältölista"),
        MeetingShot(second: 754, crop: CGRect(x: 0, y: 0.08, width: 0.78, height: 0.85), caption: "Kampanjan luonti"),
    ])
    #expect(MeetingShot.argument("00:12:34@0,0.08,0.78,0.85")?.crop?.width == 0.78)
    #expect(MeetingShot.argument("01:00:00")?.second == 3600)
}

@Test func putsEachShotUnderTheLineItFallsOn() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let meeting = MeetingFolder(url: root.appending(path: "2026-11-30-1357"))
    try FileManager.default.createDirectory(at: meeting.url, withIntermediateDirectories: true)
    try "# Muistio\n\n## Puhujat\n\n- Emma: Emma Hammer.\n".write(to: meeting.minutes, atomically: true, encoding: .utf8)
    try """
    # 2026-11-30-1357

    [00:00:10] **Emma:** Ensimmäinen rivi.

    [00:00:30] **Emma:** Toinen rivi.
    """.write(to: meeting.corrected, atomically: true, encoding: .utf8)
    let context = try #require(CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
    let image = try #require(context.makeImage())
    let jpeg = try #require(MeetingFolder.jpeg(image, maxWidth: 1800))
    let pdf = MeetingPDF(meeting: meeting, shots: [(MeetingShot(second: 20, caption: "Kampanjanäkymä"), jpeg)])
    let text = try #require(PDFDocument(data: try pdf.data())?.string)
    let first = try #require(text.range(of: "Ensimmäinen rivi."))
    let caption = try #require(text.range(of: "00:00:20 Kampanjanäkymä"))
    let second = try #require(text.range(of: "Toinen rivi."))
    #expect(first.upperBound <= caption.lowerBound && caption.upperBound <= second.lowerBound)
}
