import ImageIO
import MoonCore
import SwiftUI
import UIKit

/// Downsampling image pipeline: memory cache (cost-limited) over URLCache's disk cache.
///
/// Requests are coalesced and reference-counted at two levels:
///  - one network/disk fetch per URL, however many sizes or views want it;
///  - one decode per URL+size bucket.
/// When the last view waiting on a request goes away (cell scrolled off-screen, screen popped),
/// the underlying work is cancelled, so fast scrolling does not build a backlog of obsolete loads.
actor ImageLoader {
    static let shared = ImageLoader()

    /// Work shared by several waiters. Each waiter holds a token; the task is cancelled when the last one leaves.
    private final class Flights<T: Sendable>: @unchecked Sendable {
        struct Entry { let task: Task<T, Never>; var waiters: Set<UUID> }
        var entries: [String: Entry] = [:]
    }

    private let cache = NSCache<NSString, UIImage>()
    private let imageFlights = Flights<UIImage?>()
    private let dataFlights = Flights<Data?>()

    /// Diagnostics for tests and the Settings cache screen.
    private(set) var networkFetchCount = 0
    private(set) var cancelledCount = 0

    init() { cache.totalCostLimit = 80 * 1024 * 1024 }

    func image(for url: URL, maxPixel: CGFloat) async -> UIImage? {
        let bucket = Int((maxPixel / 100).rounded(.up)) * 100
        let key = "\(url.absoluteString)#\(bucket)"
        if let hit = cache.object(forKey: key as NSString) { return hit }
        // A larger decode of the same image already in memory is fine to reuse (SwiftUI scales it down).
        var larger = bucket + 100
        while larger <= 1600 {
            if let hit = cache.object(forKey: "\(url.absoluteString)#\(larger)" as NSString) { return hit }
            larger += 100
        }
        return await run(imageFlights, key: key) {
            Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let data = await self.run(self.dataFlights, key: url.absoluteString, start: { Self.fetchTask(url, owner: self) }) else { return nil }
                if Task.isCancelled { return nil }
                guard let image = ImageLoader.downsample(data, maxPixel: CGFloat(bucket)) else { return nil }
                await self.store(image, key: key)
                return image
            }
        }
    }

    // MARK: Flights

    private func run<T: Sendable>(_ flights: Flights<T>, key: String, start: () -> Task<T, Never>) async -> T {
        let token = UUID()
        let task: Task<T, Never>
        if var entry = flights.entries[key] {
            entry.waiters.insert(token)
            flights.entries[key] = entry
            task = entry.task
        } else {
            task = start()
            flights.entries[key] = Flights<T>.Entry(task: task, waiters: [token])
        }
        let value = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { await self.leave(flights, key: key, token: token) }
        }
        leave(flights, key: key, token: token)
        return value
    }

    private func leave<T: Sendable>(_ flights: Flights<T>, key: String, token: UUID) {
        guard var entry = flights.entries[key], entry.waiters.remove(token) != nil else { return }
        if entry.waiters.isEmpty {
            flights.entries[key] = nil
            entry.task.cancel()
            cancelledCount += 1
        } else {
            flights.entries[key] = entry
        }
    }

    private func store(_ image: UIImage, key: String) {
        let cost = Int(image.size.width * image.scale * image.size.height * image.scale * 4)
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }

    private func noteFetch() { networkFetchCount += 1 }

    private nonisolated static func fetchTask(_ url: URL, owner: ImageLoader) -> Task<Data?, Never> {
        Task.detached(priority: .userInitiated) { () -> Data? in
            let resolved = LocalFileLocator.resolve(url)
            if resolved.isFileURL { return try? Data(contentsOf: resolved) }
            await owner.noteFetch()
            var request = URLRequest(url: resolved)
            request.cachePolicy = .returnCacheDataElseLoad
            request.timeoutInterval = 20
            return try? await URLSession.shared.data(for: request).0
        }
    }

    func clearMemory() { cache.removeAllObjects() }
    func stats() -> (fetches: Int, cancelled: Int) { (networkFetchCount, cancelledCount) }

    nonisolated static func downsample(_ data: Data, maxPixel: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

enum CacheManager {
    static func configureURLCache() {
        URLCache.shared = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 300 * 1024 * 1024)
    }
    static var diskUsageBytes: Int { URLCache.shared.currentDiskUsage }
    static func clear() async {
        URLCache.shared.removeAllCachedResponses()
        await ImageLoader.shared.clearMemory()
    }
}

/// Square cover art with placeholder, fade-in and request lifetime tied to the view.
struct ArtworkView: View {
    let url: URL?
    var cornerRadius: CGFloat = Radius.m
    /// Pixel budget for decoding; pick roughly the on-screen size.
    var pixelSize: CGFloat = 400
    var isCircle = false
    /// Overrides the shape-based default (person for circles), for round artwork that is not a person.
    var placeholderSymbol: String?

    @State private var image: UIImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                ZStack {
                    placeholder
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                    }
                }
            }
            .clipShape(isCircle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
            .animation(.easeOut(duration: 0.2), value: image == nil)
            .task(id: url) {
                guard let url else { image = nil; return }
                let loaded = await ImageLoader.shared.image(for: url, maxPixel: pixelSize * scale)
                if !Task.isCancelled { image = loaded }
            }
            .accessibilityHidden(true)
    }

    private var placeholder: some View {
        LinearGradient(colors: [Theme.surfaceRaised, Theme.surface], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(Image(systemName: placeholderSymbol ?? (isCircle ? "person.fill" : "music.note")).font(.title2).foregroundStyle(Theme.textTertiary))
    }
}

/// Colours pulled from the current artwork to tint the player.
struct ArtworkPalette: Equatable {
    var primary: Color
    var secondary: Color
    static let neutral = ArtworkPalette(primary: Color(white: 0.22), secondary: Color(white: 0.08))

    static func extract(from image: UIImage) -> ArtworkPalette {
        guard let cg = image.cgImage else { return .neutral }
        let size = 24
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let ctx = CGContext(data: &pixels, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .neutral }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))

        // Bucket by hue, weighting vivid, mid-bright pixels so grey/black borders don't win.
        var buckets = [(weight: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat)](repeating: (0, 0, 0, 0), count: 12)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = CGFloat(pixels[i]) / 255, g = CGFloat(pixels[i + 1]) / 255, b = CGFloat(pixels[i + 2]) / 255
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            let weight = s * s * (0.3 + v)
            let idx = min(Int(h * 12), 11)
            buckets[idx].weight += weight
            buckets[idx].r += r * weight; buckets[idx].g += g * weight; buckets[idx].b += b * weight
        }
        let ranked = buckets.enumerated().filter { $0.element.weight > 0.01 }.sorted { $0.element.weight > $1.element.weight }
        guard let top = ranked.first?.element else {
            // Greyscale artwork.
            return ArtworkPalette(primary: Color(white: 0.3), secondary: Color(white: 0.1))
        }
        func color(_ b: (weight: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat), value: ClosedRange<CGFloat>) -> Color {
            let ui = UIColor(red: b.r / b.weight, green: b.g / b.weight, blue: b.b / b.weight, alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            ui.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            return Color(hue: h, saturation: min(s, 0.85), brightness: min(max(v, value.lowerBound), value.upperBound))
        }
        let primary = color(top, value: 0.38...0.72)
        let secondary = ranked.count > 1 ? color(ranked[1].element, value: 0.22...0.5) : color(top, value: 0.16...0.28)
        return ArtworkPalette(primary: primary, secondary: secondary)
    }
}
