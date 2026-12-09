import Foundation
import UIKit
import ImageIO
import AsyncDisplayKit
import Display

private final class SidegramDecorationAnimation: NSObject {
    let frames: [CGImage]
    let keyTimes: [NSNumber]
    let duration: TimeInterval

    init(frames: [CGImage], keyTimes: [NSNumber], duration: TimeInterval) {
        self.frames = frames
        self.keyTimes = keyTimes
        self.duration = duration
    }
}

final class SidegramAvatarDecorationNode: ASImageNode {
    private static let animationKey = "SidegramDecoration"
    private static let decodeQueue = DispatchQueue(label: "SidegramDecorationDecode", qos: .userInitiated)
    private static let cache: NSCache<NSString, SidegramDecorationAnimation> = {
        let cache = NSCache<NSString, SidegramDecorationAnimation>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    private static var loading: [String: [(SidegramDecorationAnimation?) -> Void]] = [:]

    private var decorationId: String?
    private var animationEnabled = true
    private var isDecorationAttached = false
    private var reduceMotionObserver: NSObjectProtocol?

    func setDecoration(_ id: String?, animated: Bool = true) {
        guard self.decorationId != id || self.animationEnabled != animated else {
            return
        }
        self.animationEnabled = animated
        if self.decorationId != id {
            self.decorationId = id
            self.image = id.flatMap { SidegramAvatarDecoration.image(for: $0) }
            self.isHidden = self.image == nil
        }
        if self.isNodeLoaded {
            self.layer.removeAnimation(forKey: Self.animationKey)
        }
        self.updatePlayback()
    }

    override func didEnterHierarchy() {
        super.didEnterHierarchy()
        self.isDecorationAttached = true
        self.updatePlayback()
    }

    override func didExitHierarchy() {
        super.didExitHierarchy()
        self.isDecorationAttached = false
        self.updatePlayback()
    }

    private func updatePlayback() {
        guard self.animationEnabled, self.isDecorationAttached, let id = self.decorationId, !self.isHidden else {
            if let observer = self.reduceMotionObserver {
                NotificationCenter.default.removeObserver(observer)
                self.reduceMotionObserver = nil
            }
            if self.isNodeLoaded {
                self.layer.removeAnimation(forKey: Self.animationKey)
            }
            return
        }

        if self.reduceMotionObserver == nil {
            self.reduceMotionObserver = NotificationCenter.default.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.updatePlayback()
            }
        }
        guard !UIAccessibility.isReduceMotionEnabled else {
            self.layer.removeAnimation(forKey: Self.animationKey)
            return
        }
        guard self.layer.animation(forKey: Self.animationKey) == nil else {
            return
        }

        Self.loadAnimation(id: id) { [weak self] animation in
            guard let self, let animation, self.decorationId == id, self.isDecorationAttached, self.animationEnabled,
                  !self.isHidden, !UIAccessibility.isReduceMotionEnabled,
                  self.layer.animation(forKey: Self.animationKey) == nil else {
                return
            }
            let playback = CAKeyframeAnimation(keyPath: "contents")
            playback.values = animation.frames.map { $0 as Any }
            playback.keyTimes = animation.keyTimes
            playback.duration = animation.duration
            playback.calculationMode = .discrete
            playback.repeatCount = .infinity
            self.layer.add(playback, forKey: Self.animationKey)
        }
    }

    deinit {
        if let observer = self.reduceMotionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private static func loadAnimation(id: String, completion: @escaping (SidegramDecorationAnimation?) -> Void) {
        if let animation = self.cache.object(forKey: id as NSString) {
            completion(animation)
            return
        }
        if self.loading[id] != nil {
            self.loading[id]?.append(completion)
            return
        }
        guard let decoration = SidegramAvatarDecoration.catalog.first(where: { $0.id == id }),
              let url = SidegramAvatarDecoration.resourceURL(name: decoration.resourceName, extension: "apng") else {
            completion(nil)
            return
        }
        self.loading[id] = [completion]
        self.decodeQueue.async {
            let animation = self.decodeAnimation(url: url)
            DispatchQueue.main.async {
                if let animation {
                    let bytes = animation.frames.reduce(0) { $0 + $1.bytesPerRow * $1.height }
                    self.cache.setObject(animation, forKey: id as NSString, cost: bytes)
                }
                let callbacks = self.loading.removeValue(forKey: id) ?? []
                for callback in callbacks {
                    callback(animation)
                }
            }
        }
    }

    private static func decodeAnimation(url: URL) -> SidegramDecorationAnimation? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 1 else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 144,
            kCGImageSourceShouldCacheImmediately: true
        ]
        var frames: [CGImage] = []
        var frameStarts: [TimeInterval] = []
        var duration: TimeInterval = 0

        var decodedBytes = 0
        for index in 0 ..< CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
                return nil
            }
            decodedBytes += frame.bytesPerRow * frame.height
            guard decodedBytes <= 16 * 1024 * 1024 else { return nil }
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let png = properties?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
            let delay = (png?[kCGImagePropertyAPNGUnclampedDelayTime] as? NSNumber)
                ?? (png?[kCGImagePropertyAPNGDelayTime] as? NSNumber)
            frames.append(frame)
            frameStarts.append(duration)
            duration += max(1.0 / 120.0, delay?.doubleValue ?? 1.0 / 30.0)
        }

        // Include the end time so the last frame keeps its original duration.
        frames.append(frames[frames.count - 1])
        frameStarts.append(duration)
        return SidegramDecorationAnimation(frames: frames, keyTimes: frameStarts.map { NSNumber(value: $0 / duration) }, duration: duration)
    }
}
