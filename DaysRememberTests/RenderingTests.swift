import XCTest
import SwiftUI
import WidgetKit
import ImageIO
import UniformTypeIdentifiers
@testable import DaysRemember

@MainActor
final class RenderingTests: XCTestCase {
    func testPhotoDecodeCacheSeparatesContentAndPixelLimits() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600), format: format)
        func data(_ color: UIColor) throws -> Data {
            try XCTUnwrap(renderer.image { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
            }.jpegData(compressionQuality: 0.9))
        }
        let red = try data(.red)
        let blue = try data(.blue)
        let small = try XCTUnwrap(PhotoDecodeCache.decoded(red, maximumPixelSize: 192))
        let repeated = try XCTUnwrap(PhotoDecodeCache.decoded(red, maximumPixelSize: 192))
        let large = try XCTUnwrap(PhotoDecodeCache.decoded(red, maximumPixelSize: 720))
        XCTAssertTrue(small === repeated)
        XCTAssertFalse(small === large)
        XCTAssertEqual(small.cgImage?.width, 192)
        XCTAssertEqual(large.cgImage?.width, 720)
        let other = try XCTUnwrap(PhotoDecodeCache.decoded(blue, maximumPixelSize: 192)?.cgImage)
        XCTAssertGreaterThan(pixel(other, x: 50, y: 50)[2], 240)
        XCTAssertLessThan(pixel(other, x: 50, y: 50)[0], 15)
        XCTAssertNil(PhotoDecodeCache.decoded(Data("corrupt".utf8), maximumPixelSize: 192))
        XCTAssertNil(PhotoDecodeCache.downsample(red, maximumPixelSize: 0))
        XCTAssertNil(PhotoDecodeCache.downsample(red, maximumPixelSize: .nan))
    }

    func testDownsamplingAppliesPhotoOrientation() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 600, height: 300), format: format)
            .image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
                UIColor.blue.setFill()
                context.fill(CGRect(x: 300, y: 0, width: 300, height: 300))
            }.cgImage)
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, source, [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let image = try XCTUnwrap(PhotoDecodeCache.downsample(data as Data, maximumPixelSize: 300))
        XCTAssertEqual(image.imageOrientation, .up)
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), 300)
        XCTAssertEqual(image.size.width / image.size.height,
                       CGFloat(source.height) / CGFloat(source.width), accuracy: 0.02)
        let bitmap = try XCTUnwrap(image.cgImage)
        XCTAssertGreaterThan(pixel(bitmap, x: 75, y: 225)[0], 240)
        XCTAssertGreaterThan(pixel(bitmap, x: 75, y: 75)[2], 240)
    }

    func testPhotoImportPixelBudgetAndBenchmark() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let original = UIGraphicsImageRenderer(size: CGSize(width: 4032, height: 3024), format: format)
            .image { context in
                for x in stride(from: 0, to: 4032, by: 48) {
                    UIColor(hue: CGFloat(x) / 4032, saturation: 0.6, brightness: 0.8, alpha: 1).setFill()
                    context.fill(CGRect(x: x, y: 0, width: 48, height: 3024))
                }
            }
        let input = try XCTUnwrap(original.jpegData(compressionQuality: 0.95))
        // Reference the old import algorithm on the same fixture and simulator scale.
        func legacyImport() -> Data? {
            guard let image = UIImage(data: input) else { return nil }
            let scale = min(1, 1600 / max(image.size.width, image.size.height))
            let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            return UIGraphicsImageRenderer(size: target).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }.jpegData(compressionQuality: 0.82)
        }
        var timings: [[Double]] = [[], []]
        var outputs = [Data(), Data()]
        for _ in 0..<3 {
            for variant in 0..<2 {
                let start = CFAbsoluteTimeGetCurrent()
                outputs[variant] = try autoreleasepool {
                    try XCTUnwrap(variant == 0 ? legacyImport() : PhotoDecodeCache.compressedJPEG(from: input))
                }
                timings[variant].append((CFAbsoluteTimeGetCurrent() - start) * 1000)
            }
        }
        let legacy = try XCTUnwrap(UIImage(data: outputs[0])?.cgImage)
        let optimized = try XCTUnwrap(UIImage(data: outputs[1])?.cgImage)
        XCTAssertEqual(optimized.width, 1600)
        XCTAssertEqual(optimized.height, 1200)
        XCTAssertNil(PhotoDecodeCache.compressedJPEG(from: Data()))
        let summary = "PHOTO_BENCH legacy_ms=\(timings[0].sorted()[1]) optimized_ms=\(timings[1].sorted()[1]) "
            + "legacy_pixels=\(legacy.width)x\(legacy.height) optimized_pixels=\(optimized.width)x\(optimized.height) "
            + "legacy_bytes=\(outputs[0].count) optimized_bytes=\(outputs[1].count)"
        print(summary)
        let attachment = XCTAttachment(string: summary)
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTypographyRespectsDynamicTypeAndLocalLimits() throws {
        let label = Text("31").font(Theme.sans(14, weight: .semibold))
        let normal = try render(label.environment(\.dynamicTypeSize, .large))
        let accessible = try render(label.environment(\.dynamicTypeSize, .accessibility5))
        let capped = try render(label.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .environment(\.dynamicTypeSize, .accessibility5))
        XCTAssertGreaterThan(accessible.height, normal.height)
        XCTAssertLessThan(capped.height, accessible.height)
        XCTAssertGreaterThanOrEqual(capped.height, normal.height)
    }

    func testEveryCoverStaysInsideItsFrame() throws {
        for style in PhotoStyle.allCases {
            XCTAssertNotNil(UIImage(named: style.assetName), "Missing cover: \(style.assetName)")
            let content = VStack(spacing: 0) {
                PhotoTile(style: style, flat: true, cornerRadius: 0).frame(height: 80)
                Color(.sRGB, red: 1, green: 0, blue: 0).frame(height: 20)
            }
            .frame(width: 120)
            let image = try render(content)
            XCTAssertEqual(image.width, 120, style.rawValue)
            XCTAssertEqual(image.height, 100, style.rawValue)
            let bottom = pixel(image, x: 60, y: 5)
            XCTAssertGreaterThan(bottom[0], 240, style.rawValue)
            XCTAssertLessThan(bottom[1], 15, style.rawValue)
        }
    }

    /// A photo has no size of its own; in the detail's scroll view it collapsed to a sliver.
    func testDetailCoverGivesAPhotoTheCardsHeight() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: format)
            .image { context in
                UIColor(red: 0.1, green: 0.3, blue: 0.9, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
            }.jpegData(compressionQuality: 0.9))
        var day = Day(id: "photo-cover", title: "Photo", date: Date(timeIntervalSince1970: 1_800_000_000),
                      category: .family, photo: .birthday, photoData: photo)
        let withPhoto = try render(DetailCover(day: day, tint: .pink).frame(width: 360))
        XCTAssertEqual(withPhoto.height, 288)
        XCTAssertGreaterThan(pixel(withPhoto, x: 180, y: 144)[2], 200, "the photo fills the card")

        day.photoData = nil
        XCTAssertEqual(try render(DetailCover(day: day, tint: .pink).frame(width: 360)).height, 288)
    }

    func testCacheLookupNeverDecodes() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 41, height: 29), format: format)
            .image { context in
                UIColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 41, height: 29))
            }.jpegData(compressionQuality: 0.9))
        XCTAssertNil(PhotoDecodeCache.cached(data, maximumPixelSize: 37))
        let decoded = try XCTUnwrap(PhotoDecodeCache.decoded(data, maximumPixelSize: 37))
        XCTAssertTrue(PhotoDecodeCache.cached(data, maximumPixelSize: 37) === decoded)
    }

    func testShareExportsAreSharpAndPortraitIsThreeByFour() throws {
        let day = Day(id: "share-export", title: String(repeating: "A long summer journey together ", count: 4),
                      date: Date(timeIntervalSince1970: 1_700_000_000), recurring: true, category: .travel,
                      photo: .japan, note: String(repeating: "Every day has a story worth remembering. ", count: 10))
        let info = DayInfo.compute(day)
        for template in ShareCardView.Template.allCases {
            let portrait = SharePostcard(day: day, info: info, template: template, includeNote: true, fillsHeight: true)
            let image = try XCTUnwrap(ShareCardView.renderImage(card: portrait, ratio: .portrait, scale: 2))
            XCTAssertEqual(image.size.width * image.scale, 1104, "\(template)")
            XCTAssertEqual(image.size.height / image.size.width, 4.0 / 3.0, accuracy: 0.005, "\(template)")
            let attachment = XCTAttachment(image: image)
            attachment.name = "Portrait share \(template)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let natural = SharePostcard(day: day, info: info, template: .polaroid)
        let image = try XCTUnwrap(ShareCardView.renderImage(card: natural, ratio: .natural, scale: 2))
        XCTAssertGreaterThanOrEqual(image.size.width * image.scale, 1080)
    }

    func testDefaultIllustrationsFitWithoutCropping() throws {
        for size in [CGSize(width: 300, height: 120), CGSize(width: 62, height: 72)] {
            for style in PhotoStyle.pickerOptions {
                let expected = try render(Image(style.assetName).resizable().scaledToFit()
                    .padding(min(size.width, size.height) * PhotoTile.presetInset)
                    .frame(width: size.width, height: size.height)
                    .background(Theme.coverPaper))
                let actual = try render(PhotoTile(style: style, flat: true, cornerRadius: 0)
                    .frame(width: size.width, height: size.height))
                XCTAssertEqual(UIImage(cgImage: actual).pngData(), UIImage(cgImage: expected).pngData(),
                               "\(style.rawValue) at \(size)")
            }
        }
    }

    func testTemplatePickerUsesDistinctArtworkWithoutRemappingLegacyStyles() throws {
        XCTAssertEqual(PhotoStyle.pickerOptions.count, 12)
        XCTAssertEqual(Set(PhotoStyle.pickerOptions).count, 12)
        XCTAssertEqual(Set(PhotoStyle.pickerOptions.map(\.assetName)).count, 12)
        XCTAssertEqual(Set(PhotoStyle.allCases.map(\.assetName)), Set(PhotoStyle.pickerOptions.map(\.assetName)))

        let legacyAssets: [String: [String]] = [
            "FlatFlowers": ["systemDefault", "wedding", "memorial", "health", "sketchLove", "sketchGarden"],
            "FlatCelebration": ["baby", "birthday", "sketchFamily"],
            "FlatCoast": ["japan", "sketchTravel", "sketchMountain", "sketchSea"],
            "FlatJournal": ["study", "work", "sketchWork", "sketchCafe"],
            "FlatEveryday": ["pet", "home", "sketchLife"],
        ]
        for (asset, identifiers) in legacyAssets {
            for identifier in identifiers {
                let data = try JSONEncoder().encode(identifier)
                let style = try JSONDecoder().decode(PhotoStyle.self, from: data)
                XCTAssertEqual(style.rawValue, identifier)
                XCTAssertEqual(style.assetName, asset, identifier)
            }
        }
    }

    func testEveryTemplateSurvivesPersistenceAndBackupRoundTrip() throws {
        let suite = "TemplatePersistenceTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let days = PhotoStyle.pickerOptions.map { style in
            Day(id: "template.\(style.rawValue)", title: style.displayName,
                date: Date(timeIntervalSince1970: 1_777_000_000), category: .life, photo: style)
        }
        // A store with a photo directory writes days.v2, which the widget reads.
        let store = DayStore(defaults: defaults, photoDirectory: directory)
        store.days = days
        XCTAssertEqual(DayStore(defaults: defaults, photoDirectory: directory).days, days)
        XCTAssertEqual(SharedStorage.loadDays(defaults: defaults, photoDirectory: directory), days)
        XCTAssertEqual(try DayBackup.decode(store.exportBackup()).days, days)
    }

    func testEveryTemplateAssetIsAvailableInAppAndWidget() throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let widget = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("DaysRememberWidget.appex")))
        for bundle in [Bundle.main, widget] {
            XCTAssertNotNil(UIImage(named: "WestLake", in: bundle, compatibleWith: nil))
            for style in PhotoStyle.allCases {
                XCTAssertNotNil(UIImage(named: style.assetName, in: bundle, compatibleWith: nil),
                                "\(style.assetName) in \(bundle.bundleURL.lastPathComponent)")
            }
            // The flat vectors replaced the bitmap covers, which made up most of the download.
            XCTAssertNil(UIImage(named: "CoverFlowers", in: bundle, compatibleWith: nil))
        }
    }

    func testTemplateLibraryRendersCoverAndWidgetContactSheet() throws {
        let styles = PhotoStyle.pickerOptions
        let sheet = VStack(spacing: 20) {
            ForEach(Array(stride(from: 0, to: styles.count, by: 3)), id: \.self) { start in
                HStack(alignment: .top, spacing: 16) {
                    ForEach(styles[start..<min(start + 3, styles.count)], id: \.self) { style in
                        VStack(spacing: 8) {
                            PhotoTile(style: style, flat: true, cornerRadius: 3)
                                .frame(width: 164, height: 104)
                            Text(style.displayName).font(Theme.sans(14))
                            DayWidgetCard(day: Day(id: style.rawValue, title: style.displayName,
                                                   date: Today.date.addingTimeInterval(10 * 86_400),
                                                   category: .life, photo: style), size: .small)
                                .frame(width: 164, height: 164)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.bg)
        let image = try render(sheet)
        XCTAssertEqual(image.width, 556)
        XCTAssertGreaterThan(image.height, 1100)
        attach(image, name: "All 12 template covers and small widgets")
    }

    func testUserPhotoFocusSelectsTheCorrectCrop() throws {
        let source = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        }
        for focus in [0.0, 1.0] {
            let content = PhotoTile(style: .home, imageData: source.pngData(), focusX: focus,
                                    flat: true, cornerRadius: 0)
                .frame(width: 100, height: 100)
            let color = pixel(try render(content), x: 50, y: 50)
            XCTAssertGreaterThan(color[focus == 0 ? 0 : 2], 240)
            XCTAssertLessThan(color[focus == 0 ? 2 : 0], 15)
        }
    }

    func testShareTemplatesAndWidgetSizesRender() throws {
        let day = SampleData.days[0]
        for template in ShareCardView.Template.allCases {
            let image = try render(SharePostcard(day: day, info: DayInfo.compute(day), template: template)
                .frame(width: 320))
            XCTAssertEqual(image.width, 320)
            XCTAssertGreaterThan(image.height, 180)
            attach(image, name: "Share-\(template.rawValue)")
        }
        for (size, width, height) in [(DayWidgetCard.Size.small, 164, 164),
                                      (.medium, 344, 164), (.large, 344, 344)] {
            let image = try render(DayWidgetCard(day: day, size: size)
                .frame(width: CGFloat(width), height: CGFloat(height)))
            XCTAssertEqual(image.width, width)
            XCTAssertEqual(image.height, height)
            let accessible = try render(DayWidgetCard(day: day, size: size)
                .frame(width: CGFloat(width), height: CGFloat(height))
                .environment(\.dynamicTypeSize, .accessibility5))
            XCTAssertEqual(UIImage(cgImage: image).pngData(), UIImage(cgImage: accessible).pngData())
            attach(image, name: "Widget-\(width)x\(height)")
        }
    }

    func testShareNotesRequireExplicitOptInForEveryTemplate() throws {
        let day = Day(id: "private-note", title: "纪念日",
                      date: CNDate.calendar.date(from: DateComponents(year: 2020, month: 3, day: 8))!,
                      recurring: true, category: .life, photo: .home,
                      note: "仅供自己阅读的笔记\n不应默认出现在分享图片中")
        let today = CNDate.calendar.date(from: DateComponents(year: 2026, month: 5, day: 9))!
        let info = DayInfo.compute(day, today: today)
        var withoutNote = day
        withoutNote.note = ""

        XCTAssertEqual(ShareCardView.Template.allCases.count, 4)
        for template in ShareCardView.Template.allCases {
            let postcard = SharePostcard(day: day, info: info, template: template)
            XCTAssertFalse(postcard.includeNote)
            let hidden = try render(postcard.frame(width: 320))
            let empty = try render(SharePostcard(day: withoutNote, info: info, template: template)
                .frame(width: 320))
            XCTAssertEqual(UIImage(cgImage: hidden).pngData(), UIImage(cgImage: empty).pngData(),
                           "Hidden notes must not affect \(template.rawValue)")

            let included = try render(SharePostcard(day: day, info: info, template: template, includeNote: true)
                .frame(width: 320))
            XCTAssertEqual(included.width, hidden.width)
            XCTAssertGreaterThan(included.height, hidden.height, template.rawValue)
            XCTAssertNotEqual(UIImage(cgImage: included).pngData(), UIImage(cgImage: hidden).pngData(),
                              template.rawValue)
        }
    }

    func testPolishedDayLayoutsRenderAtCompactAndAccessibleWidths() throws {
        let suite = "PolishedLayoutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DayStore(defaults: defaults)
        let today = try XCTUnwrap(CNDate.calendar.date(from: DateComponents(year: 2026, month: 4, day: 23)))
        let day = Day(id: "layout-long", title: "Long-term memories from a summer journey together",
                      date: today.addingTimeInterval(-12_000 * 86_400), category: .travel, photo: .japan, pinned: true)
        let upcoming = Day(id: "layout-upcoming", title: "下一个夏天，一起去看从未见过的海岸线",
                           date: today.addingTimeInterval(23 * 86_400), category: .travel, photo: .japan)
        let category = CategoryDefinition(id: "layout-category", name: "Journeys and the people we meet along the way",
                                          icon: "camera", colorToken: .dusty, isSystem: false)
        for width in [272.0, 342.0, 382.0] {
            for size in [DynamicTypeSize.large, .accessibility5] {
                let content = VStack(alignment: .leading, spacing: 24) {
                    HeroDayCard(day: upcoming)
                    HeroDayCard(day: day, milestone: Milestone.next(after: day.date, today: today))
                    DayListRow(day: day)
                    DayListRow(day: upcoming, monthly: true)
                    CategoryTile(category: category, coverDay: day, count: 12_345, onEdit: {})
                }
                .environment(store)
                .environment(\.currentDay, today)
                .environment(\.dynamicTypeSize, size)
                .frame(width: width)
                .background(Theme.bg)
                let image = try render(content)
                XCTAssertEqual(image.width, Int(width))
                XCTAssertGreaterThan(image.height, 300)
                attach(image, name: "Polished-layout-\(Int(width))-\(size)")
            }
        }
    }

    /// Tinted and clear Home Screens remove a widget's container background and draw what's left
    /// in one tint, by opacity; the card's own opaque background would leave a solid block.
    @MainActor
    func testWidgetCardLeavesItsBackgroundToTheSystemOutsideFullColor() throws {
        let day = Day(id: "tinted", title: "Tinted", date: Today.date, category: .life, photo: .home)
        for (mode, opaque) in [(WidgetRenderingMode.fullColor, true), (.accented, false), (.vibrant, false)] {
            let card = DayWidgetCard(day: day, size: .medium)
                .frame(width: 338, height: 158)
                .environment(\.widgetRenderingMode, mode)
            let corner = pixel(try render(card), x: 2, y: 2)
            XCTAssertEqual(corner[3] == 255, opaque, "\(mode): \(corner)")
        }
    }

    @MainActor @Observable final class Framing { var focusX = 0.5 }

    /// A list row decodes off the main actor and, when its photo is already cached, draws it from
    /// the cache. If the cache then drops it, the row must still draw its photo, not blank paper.
    @MainActor
    func testAsyncTileKeepsItsPhotoWhenTheCacheDropsIt() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let red = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300), format: format)
            .image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
            }.jpegData(compressionQuality: 0.9))
        _ = PhotoDecodeCache.decoded(red, maximumPixelSize: 256)
        let framing = Framing()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
        window.rootViewController = UIHostingController(rootView: AsyncTileHost(framing: framing, data: red))
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))

        PhotoDecodeCache.removeAll()
        framing.focusX = 0.4
        try await Task.sleep(for: .milliseconds(500))
        let snapshot = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let center = pixel(try XCTUnwrap(snapshot.cgImage), x: 60, y: 60)
        XCTAssertGreaterThan(center[0], 200, "\(center)")
        XCTAssertLessThan(center[1], 80, "\(center)")
    }

    /// Inter is under the SIL Open Font License, which must travel with every copy of the font.
    func testInterShipsWithItsLicence() throws {
        let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let widget = try XCTUnwrap(Bundle(url: plugIns.appendingPathComponent("DaysRememberWidget.appex")))
        for bundle in [Bundle.main, widget] {
            XCTAssertNotNil(bundle.url(forResource: "Inter", withExtension: "ttf"), bundle.bundlePath)
            let licence = try String(contentsOf: XCTUnwrap(bundle.url(forResource: "OFL", withExtension: "txt")), encoding: .utf8)
            XCTAssertTrue(licence.contains("SIL OPEN FONT LICENSE Version 1.1"), bundle.bundlePath)
            XCTAssertTrue(licence.contains("The Inter Project Authors"), bundle.bundlePath)
        }
    }

    /// The launch screen paints LaunchBackground before SwiftUI draws Theme.bg, and system UI outside
    /// the SwiftUI tint uses AccentColor; a mismatch shows as a flash or a stray colour.
    func testLaunchAndAccentColoursMatchTheTheme() throws {
        func rgb(_ color: UIColor) -> [Int] {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return [r, g, b, a].map { Int(($0 * 255).rounded()) }
        }
        XCTAssertEqual(rgb(try XCTUnwrap(UIColor(named: "LaunchBackground"))), rgb(UIColor(Theme.bg)))
        XCTAssertEqual(rgb(try XCTUnwrap(UIColor(named: "AccentColor"))), rgb(UIColor(Theme.accent)))
    }

    /// A photo that can't be decoded falls back to the preset in a list row, as it does in the
    /// detail and share images, rather than staying on blank paper.
    @MainActor
    func testAsyncTileShowsThePresetWhenThePhotoIsUnreadable() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 360, height: 120)
        window.rootViewController = UIHostingController(rootView: UnreadablePhotoHost())
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))

        let snapshot = try XCTUnwrap(UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.cgImage)
        // Left: decoded asynchronously; middle: synchronously; right: blank paper.
        func apart(_ a: [UInt8], _ b: [UInt8]) -> Bool { zip(a, b).contains { abs(Int($0) - Int($1)) > 24 } }
        var drawn = 0
        var blank = 0
        for x in stride(from: 4, to: 120, by: 8) {
            for y in stride(from: 4, to: 120, by: 8) {
                let paper = pixel(snapshot, x: x + 240, y: y)
                guard apart(pixel(snapshot, x: x + 120, y: y), paper) else { continue }
                drawn += 1
                if !apart(pixel(snapshot, x: x, y: y), paper) { blank += 1 }
            }
        }
        // Where the preset draws, the asynchronous tile must too; the flat art's crisp edges can
        // fall a sample either side, so a few points are allowed.
        XCTAssertGreaterThanOrEqual(drawn, 10, "the preset draws more than paper")
        XCTAssertLessThanOrEqual(blank * 10, drawn, "\(blank) of \(drawn) drawn points are blank")
    }

    private struct UnreadablePhotoHost: View {
        let unreadable = Data("not an image".utf8)
        var body: some View {
            HStack(spacing: 0) {
                PhotoTile(style: .home, imageData: unreadable, flat: true, cornerRadius: 0,
                          maximumPixelSize: 256, decodesAsynchronously: true)
                    .frame(width: 120, height: 120)
                PhotoTile(style: .home, imageData: unreadable, flat: true, cornerRadius: 0,
                          maximumPixelSize: 256)
                    .frame(width: 120, height: 120)
                Theme.coverPaper
                    .frame(width: 120, height: 120)
            }
        }
    }

    private struct AsyncTileHost: View {
        let framing: Framing
        let data: Data
        var body: some View {
            PhotoTile(style: .home, imageData: data, focusX: framing.focusX, flat: true, cornerRadius: 0,
                      maximumPixelSize: 256, decodesAsynchronously: true)
                .frame(width: 120, height: 120)
        }
    }

    private func render<V: View>(_ view: V) throws -> CGImage {
        let renderer = ImageRenderer(content: view.environment(\.dynamicTypeSize, .large))
        renderer.scale = 1
        return try XCTUnwrap(renderer.cgImage)
    }

    private func pixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8,
                                bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: -x, y: -y, width: image.width, height: image.height))
        return bytes
    }

    private func attach(_ image: CGImage, name: String) {
        let attachment = XCTAttachment(image: UIImage(cgImage: image))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
