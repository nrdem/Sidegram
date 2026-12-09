import UIKit
import AVKit
import CoreImage
import AudioWaveform
import UniversalMediaPlayer
import AccountContext

final class SidegramPlayerTimeline: UIControl {
    var value: CGFloat = 0
    var contentWidth: CGFloat = 0
    var contentOffset: CGFloat = 0
    private var startContentOffset: CGFloat = 0
    private var startX: CGFloat = 0
    private var startValue: CGFloat = 0

    private func update(_ touch: UITouch) {
        self.value = min(1, max(0, self.startValue + (self.startX - touch.location(in: self).x) / max(1, self.contentWidth)))
        self.sendActions(for: .valueChanged)
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        self.startX = touch.location(in: self).x
        self.startValue = self.value
        self.startContentOffset = self.contentOffset
        self.update(touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        self.update(touch)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if let touch {
            let x = touch.location(in: self).x
            let width = max(1, self.contentWidth)
            if abs(x - self.startX) < 4 {
                let fraction = (x - self.startContentOffset) / width
                self.value = min(1, max(0, fraction))
                self.sendActions(for: .valueChanged)
            } else {
                self.update(touch)
            }
        }
        self.sendActions(for: .primaryActionTriggered)
    }

    override func cancelTracking(with event: UIEvent?) {
        self.sendActions(for: .touchCancel)
    }

    override func accessibilityIncrement() { self.adjust(by: 0.05) }
    override func accessibilityDecrement() { self.adjust(by: -0.05) }

    private func adjust(by delta: CGFloat) {
        self.value = min(1, max(0, self.value + delta))
        self.sendActions(for: .primaryActionTriggered)
    }
}

final class SidegramCoverPlayerView: UIView {
    let artwork = UIImageView()
    let playbackSurface = UIButton(type: .custom)
    let title = UILabel()
    let artist = UILabel()
    let favorite = UIButton(type: .system)
    let queue = UIButton(type: .system)
    let close = UIButton(type: .system)
    let lyrics = UIButton(type: .system)
    let timeline = SidegramPlayerTimeline()
    var bottomReserved: CGFloat = 0 {
        didSet {
            if oldValue != self.bottomReserved { self.setNeedsLayout() }
        }
    }
    private var scrubPosition: CGFloat?
    private let route = AVRoutePickerView()
    private let routeIcon = UIImageView(image: UIImage(systemName: "tv.and.hifispeaker") ?? UIImage(systemName: "hifispeaker"))
    private let times = UILabel()
    private let shade = CAGradientLayer()
    private let waveClip = CALayer()
    private let waveform = CAShapeLayer()
    private let reflectedWaveform = CAShapeLayer()
    private let playedWaveform = CAShapeLayer()
    private let playedReflection = CAShapeLayer()
    private let playedLayers = CALayer()
    private let playedMask = CALayer()
    private var waveformSamples: [Int16] = []
    private var duration = 0.0
    private var position = 0.0
    private var rate = 0.0
    private var hasPlaybackPresentation = false
    private var updatedAt = CACurrentMediaTime()
    private var timer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.backgroundColor = UIColor(white: 0.10, alpha: 1)
        self.clipsToBounds = true
        self.layer.cornerRadius = 24
        self.layer.cornerCurve = .continuous
        self.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        self.artwork.contentMode = .scaleAspectFill
        self.artwork.clipsToBounds = true
        self.addSubview(self.artwork)
        self.shade.colors = [UIColor.black.withAlphaComponent(0.58).cgColor, UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.46).cgColor]
        self.shade.locations = [0, 0.43, 1]
        self.layer.addSublayer(self.shade)
        self.playbackSurface.isAccessibilityElement = true
        self.addSubview(self.playbackSurface)
        self.title.font = .systemFont(ofSize: 28, weight: .bold)
        self.title.numberOfLines = 2
        self.artist.font = .systemFont(ofSize: 17, weight: .medium)
        self.artist.textColor = UIColor.white.withAlphaComponent(0.75)
        self.title.textColor = .white
        for label in [self.title, self.artist, self.times] { self.addSubview(label) }

        let buttons: [(UIButton, String, String)] = [
            (self.close, "chevron.down", "Свернуть"), (self.favorite, "star", "Библиотека Sidegram"),
            (self.queue, "text.line.first.and.arrowtriangle.forward", "Очередь"),
            (self.lyrics, "quote.bubble", "Текст песни"),
        ]
        for (button, icon, label) in buttons {
            button.setImage(UIImage(systemName: icon), for: .normal)
            button.tintColor = .white
            button.backgroundColor = UIColor.black.withAlphaComponent(0.5)
            button.accessibilityLabel = label
            self.addSubview(button)
        }
        self.route.backgroundColor = self.queue.backgroundColor
        self.route.tintColor = .clear
        self.route.activeTintColor = .clear
        self.route.accessibilityLabel = "Устройство воспроизведения"
        self.routeIcon.tintColor = .white
        self.routeIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 23, weight: .medium)
        self.routeIcon.contentMode = .center
        self.addSubview(self.route)
        self.addSubview(self.routeIcon)
        self.routeIcon.isUserInteractionEnabled = false

        self.timeline.isAccessibilityElement = true
        self.timeline.accessibilityTraits = [.adjustable]
        self.timeline.accessibilityLabel = "Позиция трека"
        self.timeline.addTarget(self, action: #selector(self.updateScrub), for: .valueChanged)
        self.timeline.addTarget(self, action: #selector(self.finishScrub), for: .primaryActionTriggered)
        self.timeline.addTarget(self, action: #selector(self.cancelScrub), for: .touchCancel)
        let playedColor = UIColor(red: 1, green: 0.45, blue: 0.12, alpha: 1)
        self.waveform.fillColor = UIColor.white.withAlphaComponent(0.92).cgColor
        self.reflectedWaveform.fillColor = UIColor.white.withAlphaComponent(0.46).cgColor
        self.playedWaveform.fillColor = playedColor.cgColor
        self.playedReflection.fillColor = playedColor.withAlphaComponent(0.46).cgColor
        self.playedMask.backgroundColor = UIColor.black.cgColor
        self.playedLayers.mask = self.playedMask
        self.waveClip.masksToBounds = true
        self.layer.addSublayer(self.waveClip)
        self.waveClip.addSublayer(self.waveform)
        self.waveClip.addSublayer(self.reflectedWaveform)
        self.waveClip.addSublayer(self.playedLayers)
        self.playedLayers.addSublayer(self.playedWaveform)
        self.playedLayers.addSublayer(self.playedReflection)
        self.addSubview(self.timeline)
        self.times.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        self.times.textColor = .white
        self.times.textAlignment = .center
        self.times.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        self.times.layer.cornerRadius = 6
        self.times.clipsToBounds = true
        self.bringSubviewToFront(self.times)
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.timer?.invalidate()
        self.timer = nil
        if self.window != nil {
            let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                guard let self, self.rate > 0 else { return }
                self.updateProgress()
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    deinit { self.timer?.invalidate() }

    func setPlayback(position: Double, duration: Double, rate: Double) {
        let wasPlaying = self.rate > 0
        self.position = position
        self.duration = duration
        self.rate = rate
        self.updatedAt = CACurrentMediaTime()
        self.playbackSurface.accessibilityLabel = rate > 0 ? "Пауза" : "Воспроизвести"
        if wasPlaying != (rate > 0) || !self.hasPlaybackPresentation {
            self.hasPlaybackPresentation = true
            self.updatePresentation(animated: wasPlaying != (rate > 0))
        }
        if wasPlaying != (rate > 0) { self.setNeedsLayout() }
        self.updateProgress()
    }

    static func readWaveform(path: String) -> [Int16] {
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path), commonFormat: .pcmFormatFloat32, interleaved: false),
              file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192) else {
            return []
        }
        let length = file.length
        let bandCount = 192
        let framesPerBand = max(1, length / Int64(bandCount))
        var peaks = [Float]()
        for band in 0 ..< bandCount {
            let frame = min(length - 1, Int64(band) * framesPerBand + framesPerBand / 2)
            file.framePosition = frame
            guard (try? file.read(into: buffer, frameCount: AVAudioFrameCount(min(8192, min(framesPerBand, length - frame))))) != nil,
                  let channels = buffer.floatChannelData, buffer.frameLength > 0 else {
                return []
            }
            var sum: Float = 0
            let count = Int(buffer.frameLength)
            for index in 0 ..< count {
                let sample = channels[0][index]
                sum += sample * sample
            }
            peaks.append(sqrt(sum / Float(count)))
        }
        guard let peak = peaks.max(), peak.isFinite, peak > 0 else { return [] }
        return peaks.map { value in
            guard value.isFinite else { return 0 }
            return Int16((sqrt(min(1, value / peak)) * 31).rounded())
        }
    }

    func setWaveform(_ data: Data?) {
        guard let data, !data.isEmpty else {
            self.setWaveformSamples([])
            return
        }
        let samples = AudioWaveform(bitstream: data, bitsPerSample: 5).samples
        self.setWaveformSamples(samples.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) })
    }

    func setWaveformSamples(_ samples: [Int16]) {
        guard self.waveformSamples != samples else { return }
        self.waveformSamples = samples
        self.setNeedsLayout()
    }

    private func updatePresentation(animated: Bool) {
        let isScrubbing = self.scrubPosition != nil
        let isPlaying = self.rate > 0
        let changes = {
            self.artwork.alpha = isScrubbing ? 0.25 : (isPlaying ? 1 : 0.58)
            self.title.alpha = isScrubbing ? 0 : 1
            self.artist.alpha = self.title.alpha
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.38, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut], animations: changes)
        } else {
            changes()
        }
    }

    @objc private func updateScrub() {
        let wasScrubbing = self.scrubPosition != nil
        self.scrubPosition = self.timeline.value
        if !wasScrubbing {
            self.updatePresentation(animated: true)
            self.setNeedsLayout()
        }
        self.updateProgress()
    }

    @objc private func finishScrub() {
        guard let progress = self.scrubPosition else { return }
        self.position = self.duration * Double(progress)
        self.updatedAt = CACurrentMediaTime()
        self.cancelScrub()
    }

    @objc private func cancelScrub() {
        self.scrubPosition = nil
        self.updatePresentation(animated: true)
        self.setNeedsLayout()
        self.updateProgress()
    }

    private func updateProgress() {
        guard !self.isHidden else { return }
        let elapsed = min(self.duration, max(0, self.position + (CACurrentMediaTime() - self.updatedAt) * self.rate))
        let progress = self.scrubPosition ?? CGFloat(self.duration > 0 ? elapsed / self.duration : 0)
        self.timeline.value = progress
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let reducedMotion = UIAccessibility.isReduceMotionEnabled
        let waveX = self.waveformSamples.isEmpty ? 0 : self.waveClip.bounds.midX - self.playedLayers.bounds.width * progress
        self.timeline.contentOffset = waveX
        self.waveform.frame.origin.x = waveX
        self.reflectedWaveform.frame.origin.x = waveX
        self.playedLayers.frame.origin.x = waveX
        self.playedMask.frame = CGRect(x: 0, y: 0, width: self.playedWaveform.bounds.width * CGFloat(progress), height: self.playedWaveform.bounds.height)
        CATransaction.commit()
        func time(_ seconds: Double) -> String {
            let value = Int(max(0, seconds))
            return String(format: "%d:%02d", value / 60, value % 60)
        }
        let timeText = "\(time(self.duration * Double(progress)))  │  \(time(self.duration))"
        if self.times.text != timeText {
            self.times.text = timeText
            self.timeline.accessibilityValue = timeText
        }
        let badgeWidth = self.times.intrinsicContentSize.width + 14
        let badgeX = self.timeline.frame.midX - badgeWidth / 2
        self.times.frame = CGRect(x: badgeX, y: self.timeline.frame.minY + self.timeline.frame.height * 0.63 - 20, width: badgeWidth, height: 20)
        let travel = min(110, self.bounds.width * 0.28)
        self.artwork.center = CGPoint(x: self.bounds.midX + (0.5 - progress) * travel * (reducedMotion ? 0 : 1), y: self.bounds.midY)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.artwork.frame = self.bounds.insetBy(dx: -self.bounds.width * 0.16, dy: -self.bounds.height * 0.09)
        self.shade.frame = self.bounds
        self.playbackSurface.frame = self.bounds
        let left = max(16, self.safeAreaInsets.left + 8)
        let right = self.bounds.width - max(16, self.safeAreaInsets.right + 8)
        let top: CGFloat = 12
        let bottom = self.bounds.height - max(self.bottomReserved, self.safeAreaInsets.bottom) - 6
        let compact = bottom < 182
        self.title.font = .systemFont(ofSize: 22, weight: .bold)
        self.title.frame = CGRect(x: left, y: top, width: max(0, right - left - 52), height: 30)
        self.title.numberOfLines = 1
        self.artist.frame = CGRect(x: left, y: top + 32, width: self.title.frame.width, height: 22)
        self.close.frame = CGRect(x: right - 44, y: top, width: 44, height: 44)
        self.close.layer.cornerRadius = 15
        for (index, view) in [self.lyrics, self.queue, self.route, self.favorite].enumerated() {
            if bottom > 275 {
                view.frame = CGRect(x: right - 43, y: top + 46 + CGFloat(3 - index) * 44, width: 42, height: 42)
            } else {
                view.frame = CGRect(x: right - 44 * CGFloat(index + 1), y: top + 44, width: 42, height: 42)
            }
            view.layer.cornerRadius = 14
        }
        self.routeIcon.frame = self.route.frame
        let waveformHeight: CGFloat = compact ? 42 : min(133, floor(bottom * 0.36))
        let waveLeft = self.safeAreaInsets.left + 4
        let waveWidth = max(0, self.bounds.width - waveLeft - self.safeAreaInsets.right - 4)
        self.timeline.frame = CGRect(x: waveLeft, y: bottom - waveformHeight - 8, width: waveWidth, height: waveformHeight)
        let waveFrame = self.timeline.frame
        self.waveClip.frame = waveFrame
        let contentWidth = waveFrame.width * (self.waveformSamples.isEmpty ? 1 : 1.65)
        let waveformBounds = CGRect(x: 0, y: 0, width: contentWidth, height: waveFrame.height)
        self.timeline.contentWidth = contentWidth
        self.waveform.frame = waveformBounds
        self.reflectedWaveform.frame = waveformBounds
        self.playedLayers.frame = waveformBounds
        self.playedWaveform.frame = self.playedLayers.bounds
        self.playedReflection.frame = self.playedLayers.bounds
        let path = CGMutablePath()
        let reflection = CGMutablePath()
        let count = min(self.waveformSamples.count, max(1, Int(waveFrame.width / 3)))
        let baseline = waveFrame.height * 0.63
        if count > 0 {
            let step = contentWidth / CGFloat(count)
            for index in 0 ..< count {
                let sample = self.waveformSamples[index * self.waveformSamples.count / count]
                let height = max(2, (baseline - 2) * CGFloat(sample) / 31)
                let x = CGFloat(index) * step
                path.addRect(CGRect(x: x, y: baseline - height, width: step * 0.63, height: height))
                reflection.addRect(CGRect(x: x, y: baseline + 2, width: step * 0.63, height: height * 0.56))
            }
        } else {
            path.addRoundedRect(in: CGRect(x: 0, y: baseline, width: waveFrame.width, height: 2), cornerWidth: 1, cornerHeight: 1)
        }
        self.waveform.path = path
        self.playedWaveform.path = path
        self.reflectedWaveform.path = reflection
        self.playedReflection.path = reflection
        self.updateProgress()
    }
}


final class SidegramLyricsController: UIViewController, UITextViewDelegate {
    private let lyricsView = UITextView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let artworkView = UIImageView()
    private let coverView = UIImageView()
    private let seek: (Double) -> Void
    private lazy var lineTap = UITapGestureRecognizer(target: self, action: #selector(self.seekToLine(_:)))
    private var lines: [SidegramLyrics.Line] = []
    private var ranges: [NSRange?] = []
    private var highlightedIndex: Int?
    private var lineTransition: (view: UIImageView, range: NSRange)?
    private var lastSeekId: Int?
    private var needsScroll = true
    private var manualScrollUntil: Double = 0
    private var status: MediaPlayerStatus?
    private var tickTimer: Timer?
    private var isVisible = false
    private var requestedDuration: Int?
    private var requestRevision = 0
    private var syncedFont: UIFont {
        UIFontMetrics(forTextStyle: .title2).scaledFont(for: .systemFont(ofSize: 24, weight: .semibold))
    }
    private let quietColor = UIColor.white.withAlphaComponent(0.52)
    private var artwork: UIImage?
    private static let artworkContext = CIContext()

    func updateArtwork(_ image: UIImage?) {
        guard let image, self.artwork !== image else { return }
        self.artwork = image
        self.coverView.image = image
        self.coverView.isHidden = false
        if self.isViewLoaded {
            self.renderArtwork()
        }
    }

    private func renderArtwork() {
        guard let artwork = self.artwork, let input = CIImage(image: artwork) else { return }
        let extent = input.extent
        let ratio = min(1.0, 360.0 / max(extent.width, extent.height))
        let scaled = input.transformed(by: CGAffineTransform(scaleX: ratio, y: ratio))
        let blurred = scaled.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 20.0])
        if let result = Self.artworkContext.createCGImage(blurred, from: scaled.extent) {
            self.artworkView.image = UIImage(cgImage: result)
        }
    }

    init(track: String, artist: String, status: MediaPlayerStatus?, artwork: UIImage?, seek: @escaping (Double) -> Void) {
        self.seek = seek
        self.status = status
        self.artwork = artwork
        super.init(nibName: nil, bundle: nil)
        self.title = "Текст песни"
        self.titleLabel.text = track
        self.artistLabel.text = artist
    }

    func updateTrack(title: String?, artist: String?, status: MediaPlayerStatus?, artwork: UIImage?) {
        self.status = status
        self.titleLabel.text = title
        self.artistLabel.text = artist
        self.artwork = nil
        self.artworkView.image = nil
        self.coverView.image = nil
        self.coverView.isHidden = true
        self.updateArtwork(artwork)
        self.lastSeekId = nil
        self.manualScrollUntil = 0
        if self.isViewLoaded {
            self.requestLyrics()
        }
    }

    func updatePlayback(_ status: MediaPlayerStatus?) {
        self.status = status
        guard self.isViewLoaded else { return }
        if self.requestedDuration == 0, self.durationForRequest > 0, self.lines.isEmpty {
            self.requestLyrics()
        }
        let didSeek = status?.seekId != self.lastSeekId
        self.lastSeekId = status?.seekId
        if didSeek {
            self.manualScrollUntil = 0
            self.needsScroll = true
        }
        self.updateHighlight(animated: !didSeek)
        self.updateTimer()
    }

    private var durationForRequest: Int {
        SidegramLyrics.duration(for: self.status)
    }

    private func requestLyrics() {
        self.finishLineTransition()
        self.requestRevision += 1
        let revision = self.requestRevision
        self.lines = []
        self.ranges = []
        self.highlightedIndex = nil
        self.needsScroll = true
        self.updateTimer()
        self.lyricsView.font = .preferredFont(forTextStyle: .body)
        self.lyricsView.textColor = .white
        self.lyricsView.isSelectable = true
        self.lineTap.isEnabled = false
        self.lyricsView.text = "Ищем текст песни…"
        self.lyricsView.setContentOffset(.zero, animated: false)
        self.updateLyricsInsets()
        guard let track = SidegramLyrics.Track(title: self.titleLabel.text, artist: self.artistLabel.text, duration: self.durationForRequest) else {
            self.requestedDuration = nil
            self.lyricsView.text = "Текст песни недоступен."
            return
        }
        self.requestedDuration = track.duration
        SidegramLyrics.fetch(track) { [weak self] result in
            guard let self, self.requestRevision == revision else { return }
            switch result {
            case let .success(lyrics):
                self.showLyrics(lyrics)
            case .failure(.notFound):
                self.lyricsView.text = "Текст песни не найден."
            case .failure(.unavailable):
                self.lyricsView.text = "Не удалось загрузить текст. Попробуй позже."
            }
        }
    }

    private func showLyrics(_ lyrics: SidegramLyrics) {
        let lines = lyrics.lines ?? []
        guard lines.contains(where: { !$0.text.isEmpty }) else {
            self.lyricsView.text = lyrics.text
            return
        }
        self.lines = lines
        self.lyricsView.isSelectable = false
        self.lineTap.isEnabled = true
        self.renderTimedLyrics()
        self.updateLyricsInsets()
        self.updateHighlight(animated: false)
        self.updateTimer()
    }

    private func renderTimedLyrics() {
        let lyrics = NSMutableAttributedString(string: "")
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 19
        paragraph.lineSpacing = 3
        let attributes: [NSAttributedString.Key: Any] = [
            .font: self.syncedFont, .foregroundColor: self.quietColor, .paragraphStyle: paragraph
        ]
        self.ranges = self.lines.map { line in
            guard !line.text.isEmpty else { return nil }
            let start = lyrics.length
            lyrics.append(NSAttributedString(string: line.text + "\n", attributes: attributes))
            return NSRange(location: start, length: lyrics.length - start)
        }
        self.lyricsView.attributedText = lyrics
        self.highlightedIndex = nil
        self.needsScroll = true
    }

    private var isPlaying: Bool {
        if case .playing? = self.status?.status { return true }
        return false
    }

    private func updateTimer() {
        if !self.isVisible || !self.isPlaying || self.lines.isEmpty {
            self.tickTimer?.invalidate()
            self.tickTimer = nil
        } else if self.tickTimer == nil {
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.updateHighlight(animated: true)
            }
            timer.tolerance = 0.025
            self.tickTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func updateHighlight(animated: Bool) {
        guard let status = self.status, !self.lines.isEmpty else { return }
        let index = SidegramLyrics.lineIndex(in: self.lines, at: SidegramLyrics.position(for: status))
        let lineChanged = index != self.highlightedIndex
        if lineChanged || !animated {
            self.finishLineTransition()
        }
        if lineChanged {
            let storage = self.lyricsView.textStorage
            storage.beginEditing()
            if let previous = self.highlightedIndex, let range = self.ranges[previous] {
                storage.addAttribute(.foregroundColor, value: self.quietColor, range: range)
            }
            if let index, let range = self.ranges[index] {
                storage.addAttribute(.foregroundColor, value: UIColor.white, range: range)
            }
            storage.endEditing()
            self.highlightedIndex = index
            self.needsScroll = true
        }
        guard self.isVisible, !self.lyricsView.isTracking, !self.lyricsView.isDragging, !self.lyricsView.isDecelerating,
              CACurrentMediaTime() >= self.manualScrollUntil, self.needsScroll else { return }
        if let index, self.ranges[index] == nil { return }
        self.needsScroll = false
        guard let index, let range = self.ranges[index] else {
            self.lyricsView.setContentOffset(.zero, animated: animated && !UIAccessibility.isReduceMotionEnabled)
            return
        }
        let layout = self.lyricsView.layoutManager
        layout.ensureLayout(for: self.lyricsView.textContainer)
        let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let rect = layout.boundingRect(forGlyphRange: glyphs, in: self.lyricsView.textContainer)
        let screenCenter = self.lyricsView.convert(CGPoint(x: self.view.bounds.midX, y: self.view.bounds.midY), from: self.view)
        let viewportCenter = screenCenter.y - self.lyricsView.bounds.minY
        let y = rect.midY + self.lyricsView.textContainerInset.top - viewportCenter
        let maxOffset = max(0, self.lyricsView.contentSize.height - self.lyricsView.bounds.height)
        let offset = CGPoint(x: 0, y: min(maxOffset, max(0, y)))
        let canAnimate = animated && !UIAccessibility.isReduceMotionEnabled
        if canAnimate && lineChanged {
            let style = SidegramLyricsAnimation.Surface.player.animation
            self.animateLine(range: range, glyphs: glyphs, rect: rect, style: style)
        }
        self.lyricsView.setContentOffset(offset, animated: canAnimate)
    }

    private func finishLineTransition() {
        guard let transition = self.lineTransition else { return }
        self.lineTransition = nil
        transition.view.removeFromSuperview()
        if NSMaxRange(transition.range) <= self.lyricsView.textStorage.length {
            self.lyricsView.textStorage.addAttribute(.foregroundColor, value: UIColor.white, range: transition.range)
        }
    }

    private func animateLine(range: NSRange, glyphs: NSRange, rect: CGRect, style: SidegramLyricsAnimation) {
        guard rect.width > 0, rect.height > 0 else { return }
        let bounds = rect.integral.insetBy(dx: -2, dy: -2)
        let layout = self.lyricsView.layoutManager
        let image = UIGraphicsImageRenderer(size: bounds.size).image { _ in
            layout.drawGlyphs(forGlyphRange: glyphs, at: CGPoint(x: -bounds.minX, y: -bounds.minY))
        }
        let inset = self.lyricsView.textContainerInset
        let overlay = UIImageView(frame: bounds.offsetBy(dx: inset.left, dy: inset.top))
        overlay.isUserInteractionEnabled = false
        overlay.accessibilityElementsHidden = true
        overlay.image = image
        self.lyricsView.addSubview(overlay)
        self.lineTransition = (overlay, range)
        self.lyricsView.textStorage.addAttribute(.foregroundColor, value: UIColor.clear, range: range)
        overlay.alpha = 0

        let done: (Bool) -> Void = { [weak self, weak overlay] _ in
            guard let self, self.lineTransition?.view === overlay else { return }
            self.finishLineTransition()
        }
        switch style {
        case .blurAndFade:
            if let source = CIImage(image: image),
               let blurred = Self.artworkContext.createCGImage(source.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 3]), from: source.extent) {
                let blur = UIImageView(image: UIImage(cgImage: blurred, scale: image.scale, orientation: .up))
                blur.frame = overlay.bounds
                overlay.addSubview(blur)
                overlay.image = nil
                UIView.animate(withDuration: 0.40, delay: 0, options: [.allowUserInteraction], animations: {
                    overlay.alpha = 1
                    blur.alpha = 0
                    overlay.image = image
                }, completion: done)
            } else {
                UIView.animate(withDuration: 0.28, animations: { overlay.alpha = 1 }, completion: done)
            }
        case .scale:
            overlay.transform = CGAffineTransform(scaleX: 0.84, y: 0.84)
            UIView.animate(withDuration: 0.35, delay: 0, options: [.allowUserInteraction, .curveEaseOut], animations: {
                overlay.alpha = 1
                overlay.transform = .identity
            }, completion: done)
        case .spring:
            overlay.transform = CGAffineTransform(translationX: 0, y: 12)
            UIView.animate(withDuration: 0.46, delay: 0, usingSpringWithDamping: 0.66, initialSpringVelocity: 0, options: [.allowUserInteraction], animations: {
                overlay.alpha = 1
                overlay.transform = .identity
            }, completion: done)
        default:
            self.finishLineTransition()
        }
    }

    @objc private func seekToLine(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended, let status = self.status, status.duration > 0 else { return }
        let container = self.lyricsView.textContainer
        let layout = self.lyricsView.layoutManager
        layout.ensureLayout(for: container)
        var location = gesture.location(in: self.lyricsView)
        location.x -= self.lyricsView.textContainerInset.left
        location.y -= self.lyricsView.textContainerInset.top
        let glyph = layout.glyphIndex(for: location, in: container)
        guard glyph < layout.numberOfGlyphs,
              layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).contains(location) else { return }
        let character = layout.characterIndexForGlyph(at: glyph)
        guard let index = self.ranges.firstIndex(where: { range in
            range.map { NSLocationInRange(character, $0) } ?? false
        }) else { return }
        self.seek(min(status.duration, self.lines[index].time))
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        self.manualScrollUntil = CACurrentMediaTime() + 4
        self.needsScroll = true
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        self.manualScrollUntil = CACurrentMediaTime() + 4
    }

    private func updateLyricsInsets() {
        let screenCenter = self.lyricsView.convert(CGPoint(x: self.view.bounds.midX, y: self.view.bounds.midY), from: self.view)
        let viewportCenter = screenCenter.y - self.lyricsView.bounds.minY
        let top = self.lines.isEmpty ? 16.0 : max(16.0, viewportCenter)
        let bottom = self.lines.isEmpty ? 24.0 : max(24.0, self.lyricsView.bounds.height - viewportCenter)
        let insets = UIEdgeInsets(top: top, left: 16, bottom: bottom, right: 16)
        if self.lyricsView.textContainerInset != insets {
            self.lyricsView.textContainerInset = insets
            self.needsScroll = true
        }
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .black
        self.artworkView.contentMode = .scaleAspectFill
        self.artworkView.clipsToBounds = true
        self.artworkView.frame = self.view.bounds
        self.artworkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(self.artworkView)
        self.renderArtwork()

        let shade = UIView(frame: self.view.bounds)
        shade.backgroundColor = UIColor.black.withAlphaComponent(0.36)
        shade.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(shade)

        self.titleLabel.font = .preferredFont(forTextStyle: .title2)
        self.titleLabel.textColor = .white
        self.titleLabel.numberOfLines = 2
        self.artistLabel.font = .preferredFont(forTextStyle: .subheadline)
        self.artistLabel.textColor = UIColor.white.withAlphaComponent(0.75)
        let labels = UIStackView(arrangedSubviews: [self.titleLabel, self.artistLabel])
        labels.axis = .vertical
        labels.spacing = 4
        self.coverView.image = self.artwork
        self.coverView.isHidden = self.artwork == nil
        self.coverView.contentMode = .scaleAspectFill
        self.coverView.clipsToBounds = true
        self.coverView.layer.cornerRadius = 8
        let coverWidth = self.coverView.widthAnchor.constraint(equalToConstant: 54)
        coverWidth.priority = .defaultHigh
        coverWidth.isActive = true
        self.coverView.heightAnchor.constraint(equalToConstant: 54).isActive = true
        let heading = UIStackView(arrangedSubviews: [self.coverView, labels])
        heading.alignment = .center
        heading.spacing = 12
        heading.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(heading)
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        close.tintColor = .white
        close.accessibilityLabel = "Закрыть"
        close.addTarget(self, action: #selector(self.closeLyrics), for: .touchUpInside)
        close.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(close)
        self.lyricsView.backgroundColor = .clear
        self.lyricsView.textColor = .white
        self.lyricsView.font = .preferredFont(forTextStyle: .body)
        self.lyricsView.adjustsFontForContentSizeCategory = true
        self.lyricsView.isEditable = false
        self.lyricsView.delegate = self
        self.lyricsView.alwaysBounceVertical = true
        self.lineTap.cancelsTouchesInView = false
        self.lineTap.require(toFail: self.lyricsView.panGestureRecognizer)
        self.lyricsView.addGestureRecognizer(self.lineTap)
        self.lyricsView.contentInsetAdjustmentBehavior = .never
        self.lyricsView.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 24, right: 16)
        self.lyricsView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(self.lyricsView)
        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor, constant: 22),
            heading.leadingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.leadingAnchor, constant: 22),
            heading.trailingAnchor.constraint(lessThanOrEqualTo: close.leadingAnchor, constant: -12),
            close.topAnchor.constraint(equalTo: heading.topAnchor),
            close.trailingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),
            self.lyricsView.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 12),
            self.lyricsView.bottomAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.bottomAnchor),
            self.lyricsView.leadingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.leadingAnchor),
            self.lyricsView.trailingAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.trailingAnchor)
        ])
        self.requestLyrics()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.updateLyricsInsets()
        if self.needsScroll {
            self.updateHighlight(animated: false)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.isVisible = true
        self.updateHighlight(animated: false)
        self.updateTimer()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        self.isVisible = false
        self.finishLineTransition()
        self.updateTimer()
    }

    @objc private func closeLyrics() {
        self.dismiss(animated: true)
    }

    deinit {
        self.tickTimer?.invalidate()
    }
}
