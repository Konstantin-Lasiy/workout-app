import CoreGraphics
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Decoded frames of an animated GIF plus their presentation timings.
///
/// `@unchecked Sendable` because `CGImage` is an immutable Core Foundation
/// value that is safe to hand between actors, but is not formally marked as
/// such on every SDK Ludus builds against.
public struct GIFFrames: @unchecked Sendable {
    public let images: [CGImage]
    /// Cumulative end time of each frame, in seconds.
    private let frameEndTimes: [Double]
    public let totalDuration: Double
    public let pixelSize: CGSize

    init(images: [CGImage], delays: [Double]) {
        self.images = images
        var running = 0.0
        var ends: [Double] = []
        ends.reserveCapacity(delays.count)
        for delay in delays {
            running += delay
            ends.append(running)
        }
        self.frameEndTimes = ends
        self.totalDuration = running
        if let first = images.first {
            self.pixelSize = CGSize(width: first.width, height: first.height)
        } else {
            self.pixelSize = .zero
        }
    }

    /// The frame showing at `time` seconds into a looping playback.
    public func image(at time: Double) -> CGImage? {
        guard !images.isEmpty else { return nil }
        guard images.count > 1, totalDuration > 0 else { return images.first }
        let position = time.truncatingRemainder(dividingBy: totalDuration)
        // Frame counts are small (GIFs here are ~15-30 frames), so a linear
        // scan beats the overhead of anything cleverer.
        for (index, end) in frameEndTimes.enumerated() where position < end {
            return images[index]
        }
        return images.last
    }
}

/// Loads animated GIFs with ImageIO. No third-party dependencies.
public enum GIFLoader {
    /// Shortest delay any real viewer honours; GIFs claiming faster are clamped.
    static let minimumFrameDelay: Double = 0.02
    /// Fallback when a frame declares no delay at all.
    static let defaultFrameDelay: Double = 0.1

    /// Decodes every frame of the GIF at `url`.
    ///
    /// - Parameter maximumPixelSize: when set, frames are downsampled so their
    ///   longest edge is at most this many pixels. Worth using for list rows.
    /// - Returns: nil when the file is missing or is not a decodable image.
    public static func load(url: URL, maximumPixelSize: Int? = nil) -> GIFFrames? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }

        var frameOptions: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        if let maximumPixelSize {
            frameOptions[kCGImageSourceCreateThumbnailFromImageAlways] = true
            frameOptions[kCGImageSourceThumbnailMaxPixelSize] = maximumPixelSize
        }

        var images: [CGImage] = []
        var delays: [Double] = []
        images.reserveCapacity(count)
        delays.reserveCapacity(count)

        for index in 0..<count {
            let image: CGImage? = maximumPixelSize == nil
                ? CGImageSourceCreateImageAtIndex(source, index, frameOptions as CFDictionary)
                : CGImageSourceCreateThumbnailAtIndex(source, index, frameOptions as CFDictionary)
            guard let image else { continue }
            images.append(image)
            delays.append(frameDelay(source: source, index: index))
        }

        guard !images.isEmpty else { return nil }
        return GIFFrames(images: images, delays: delays)
    }

    private static func frameDelay(source: CGImageSource, index: Int) -> Double {
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
            let gif = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        else {
            return defaultFrameDelay
        }
        // Unclamped is the authored value; the clamped one is already floored at
        // 0.1s by some encoders and makes fast GIFs look sluggish.
        let unclamped = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double
        let clamped = gif[kCGImagePropertyGIFDelayTime] as? Double
        let delay = unclamped ?? clamped ?? defaultFrameDelay
        return delay < minimumFrameDelay ? defaultFrameDelay : delay
    }
}

/// Plays an animated GIF from a file URL, looping forever.
///
/// Frames are decoded off the main actor when the view appears and playback is
/// driven by `TimelineView(.animation)`, so there is no timer to manage and the
/// system pauses it automatically when the view is off screen.
///
/// ```swift
/// GIFView(url: ExerciseMedia.gifURL(for: exercise, in: .main))
///     .frame(width: 44, height: 44)
/// ```
public struct GIFView<Placeholder: View>: View {
    private let url: URL?
    private let isAnimating: Bool
    private let maximumPixelSize: Int?
    private let placeholder: Placeholder

    @State private var frames: GIFFrames?
    @State private var didFail = false

    /// - Parameters:
    ///   - url: file URL of the GIF; a nil URL renders the placeholder.
    ///   - isAnimating: set false to hold on the first frame.
    ///   - maximumPixelSize: downsample cap in pixels for the longest edge.
    public init(
        url: URL?,
        isAnimating: Bool = true,
        maximumPixelSize: Int? = nil,
        @ViewBuilder placeholder: () -> Placeholder
    ) {
        self.url = url
        self.isAnimating = isAnimating
        self.maximumPixelSize = maximumPixelSize
        self.placeholder = placeholder()
    }

    public var body: some View {
        content
            .task(id: url) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if let frames, let first = frames.images.first {
            if isAnimating, frames.images.count > 1 {
                TimelineView(.animation) { context in
                    let time = context.date.timeIntervalSinceReferenceDate
                    Image(decorative: frames.image(at: time) ?? first, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                }
            } else {
                Image(decorative: first, scale: 1)
                    .resizable()
                    .interpolation(.medium)
            }
        } else {
            placeholder
        }
    }

    private func load() async {
        frames = nil
        didFail = false
        guard let url else { return }
        let size = maximumPixelSize
        // Decoding a few dozen frames is too slow for the main actor.
        let loaded = await Task.detached(priority: .userInitiated) {
            GIFLoader.load(url: url, maximumPixelSize: size)
        }.value
        guard !Task.isCancelled else { return }
        frames = loaded
        didFail = loaded == nil
    }
}

extension GIFView where Placeholder == GIFPlaceholder {
    /// GIF view with the standard neutral placeholder.
    public init(url: URL?, isAnimating: Bool = true, maximumPixelSize: Int? = nil) {
        self.init(url: url, isAnimating: isAnimating, maximumPixelSize: maximumPixelSize) {
            GIFPlaceholder()
        }
    }
}

/// Neutral fill shown while a GIF decodes, or when there is no media for an exercise.
public struct GIFPlaceholder: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Tokens.Colors.placeholderFill)
            .overlay {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(Tokens.Colors.secondaryText)
                    .font(.caption)
            }
    }
}
