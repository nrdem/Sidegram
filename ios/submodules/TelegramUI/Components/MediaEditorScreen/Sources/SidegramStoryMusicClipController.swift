import UIKit
import AVFoundation
import AccountContext
import MediaEditor

struct SidegramStoryMusicClip {
    var start: Double
    var duration: Double
    var volume: Float
    var backgroundOpacity: CGFloat
    var lyrics: MediaEditorStoryLyrics?
}

enum SidegramStoryMusicArtwork {
    static let size = CGSize(width: 248.0, height: 66.0)
    private static let playRect = CGRect(x: 44.0, y: 38.0, width: 20.0, height: 20.0)

    static func playbackRect(in bounds: CGRect) -> CGRect {
        let scale = bounds.width / self.size.width
        return CGRect(x: bounds.minX + self.playRect.minX * scale, y: bounds.minY + self.playRect.minY * scale,
                      width: self.playRect.width * scale, height: self.playRect.height * scale)
    }

    static func image(title: String, artist: String?, cover: UIImage?, opacity: CGFloat, playing: Bool = false) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        return UIGraphicsImageRenderer(size: self.size, format: format).image { _ in
            UIColor(red: 0.11, green: 0.14, blue: 0.21, alpha: opacity).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: self.size), cornerRadius: 16.0).fill()

            let coverRect = CGRect(x: 8.0, y: 8.0, width: 50.0, height: 50.0)
            if let cover, cover.size.width > 0.0, cover.size.height > 0.0 {
                UIGraphicsGetCurrentContext()?.saveGState()
                UIBezierPath(roundedRect: coverRect, cornerRadius: 10.0).addClip()
                let scale = max(coverRect.width / cover.size.width, coverRect.height / cover.size.height)
                let size = CGSize(width: cover.size.width * scale, height: cover.size.height * scale)
                cover.draw(in: CGRect(x: coverRect.midX - size.width / 2.0, y: coverRect.midY - size.height / 2.0, width: size.width, height: size.height))
                UIGraphicsGetCurrentContext()?.restoreGState()
            } else {
                UIColor(red: 0.21, green: 0.36, blue: 0.62, alpha: 1.0).setFill()
                UIBezierPath(roundedRect: coverRect, cornerRadius: 10.0).fill()
                UIImage(systemName: "music.note")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                    .draw(in: coverRect.insetBy(dx: 14.0, dy: 14.0))
            }

            UIColor(red: 0.22, green: 0.48, blue: 0.88, alpha: 1.0).setFill()
            UIBezierPath(ovalIn: self.playRect).fill()
            let symbol = UIImage(systemName: playing ? "pause.fill" : "play.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
            symbol?.draw(in: self.playRect.insetBy(dx: 5.0, dy: 5.0))

            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            func draw(_ text: String, y: CGFloat, font: UIFont) {
                let shadow = NSShadow()
                shadow.shadowColor = UIColor.black.withAlphaComponent(0.65)
                shadow.shadowBlurRadius = 3.0
                (text as NSString).draw(with: CGRect(x: 73.0, y: y, width: 164.0, height: 19.0),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: [.font: font, .foregroundColor: UIColor.white, .paragraphStyle: paragraph, .shadow: shadow], context: nil)
            }
            draw(title, y: artist?.isEmpty == false ? 14.0 : 24.0, font: .systemFont(ofSize: 15.0, weight: .semibold))
            if let artist, !artist.isEmpty {
                draw(artist, y: 34.0, font: .systemFont(ofSize: 12.0, weight: .medium))
            }
        }
    }
}

final class SidegramStoryMusicClipController: UIViewController {
    private let titleText: String
    private let artist: String?
    private let cover: UIImage?
    private let player: AVPlayer
    private var clip: SidegramStoryMusicClip
    private let artwork = UIImageView()
    private let previewButton = UIButton(type: .custom)
    private let lyricsPicker = UISegmentedControl(items: ["Обложка", "Крупный текст", "Строки"])
    private let lyricsPreview = UIImageView()
    private let lyricsStatus = UILabel()
    private var lyricsLines: [MediaEditorStoryLyrics.Line]
    private var lyricsTimeObserver: Any?
    private var lyricsRenderer: MediaEditorStoryLyricsRenderer?
    private let trackDuration: Int
    private let volumeSlider = UISlider()
    private let backgroundSlider = UISlider()
    private let volumeLabel = UILabel()
    private let backgroundLabel = UILabel()
    private var playbackObserver: NSObjectProtocol?
    private var previewGeneration = 0

    var apply: ((SidegramStoryMusicClip) -> Void)?
    var remove: (() -> Void)?
    var replace: (() -> Void)?
    var closed: (() -> Void)?

    init(title: String, artist: String?, cover: UIImage?, url: URL, trackDuration: Double, clip: SidegramStoryMusicClip) {
        self.titleText = title
        self.artist = artist
        self.cover = cover
        self.clip = clip
        self.lyricsLines = clip.lyrics?.lines ?? []
        self.trackDuration = trackDuration.isFinite && trackDuration > 0 && trackDuration <= 3600 ? Int(trackDuration.rounded()) : 0
        self.player = AVPlayer(url: url)
        super.init(nibName: nil, bundle: nil)
        self.title = "Музыка в сторис"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1.0)
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(self.cancelPressed))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(self.applyPressed))

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(scrollView)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12.0
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        let card = UIView()
        card.addSubview(self.artwork)
        card.addSubview(self.previewButton)
        self.artwork.frame = CGRect(origin: .zero, size: SidegramStoryMusicArtwork.size)
        self.previewButton.frame = SidegramStoryMusicArtwork.playbackRect(in: self.artwork.bounds).insetBy(dx: -12.0, dy: -12.0)
        self.previewButton.addTarget(self, action: #selector(self.togglePreview), for: .touchUpInside)
        card.translatesAutoresizingMaskIntoConstraints = false
        let cardRow = UIView()
        cardRow.addSubview(card)
        stack.addArrangedSubview(cardRow)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16.0),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20.0),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20.0),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20.0),
            card.widthAnchor.constraint(equalToConstant: SidegramStoryMusicArtwork.size.width),
            card.heightAnchor.constraint(equalToConstant: SidegramStoryMusicArtwork.size.height),
            card.centerXAnchor.constraint(equalTo: cardRow.centerXAnchor),
            card.topAnchor.constraint(equalTo: cardRow.topAnchor),
            card.bottomAnchor.constraint(equalTo: cardRow.bottomAnchor)
        ])

        self.lyricsPicker.selectedSegmentIndex = self.clip.lyrics?.style == .line ? 1 : self.clip.lyrics?.style == .scrolling ? 2 : 0
        self.lyricsPicker.setEnabled(!self.lyricsLines.isEmpty, forSegmentAt: 1)
        self.lyricsPicker.setEnabled(!self.lyricsLines.isEmpty, forSegmentAt: 2)
        self.lyricsPicker.addTarget(self, action: #selector(self.changeLyricsStyle), for: .valueChanged)
        stack.addArrangedSubview(self.lyricsPicker)
        self.lyricsStatus.font = .preferredFont(forTextStyle: .footnote)
        self.lyricsStatus.textColor = .secondaryLabel
        self.lyricsStatus.numberOfLines = 0
        stack.addArrangedSubview(self.lyricsStatus)
        self.lyricsPreview.contentMode = .scaleAspectFit
        let lyricsHeight = self.lyricsPreview.heightAnchor.constraint(equalToConstant: MediaEditorStoryLyrics.size.height)
        lyricsHeight.priority = .defaultHigh
        lyricsHeight.isActive = true
        stack.addArrangedSubview(self.lyricsPreview)
        self.lyricsPreview.isHidden = self.clip.lyrics == nil
        self.refreshLyricsPreview(at: self.clip.start, force: true)
        self.loadLyrics()
        self.lyricsTimeObserver = self.player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            self?.refreshLyricsPreview(at: time.seconds)
        }

        let controls = UIStackView()
        controls.axis = .vertical
        controls.spacing = 10.0
        stack.addArrangedSubview(controls)
        for (label, slider, name, iconName) in [
            (self.volumeLabel, self.volumeSlider, "Громкость", "speaker.wave.2.fill"),
            (self.backgroundLabel, self.backgroundSlider, "Прозрачность фона", "circle.lefthalf.filled")
        ] {
            label.font = .preferredFont(forTextStyle: .subheadline)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .white
            slider.accessibilityLabel = name
            slider.addTarget(self, action: #selector(self.sliderChanged(_:)), for: .valueChanged)
            let icon = UIImageView(image: UIImage(systemName: iconName))
            icon.tintColor = .systemBlue
            icon.contentMode = .scaleAspectFit
            icon.widthAnchor.constraint(equalToConstant: 22.0).isActive = true
            let heading = UIStackView(arrangedSubviews: [icon, label])
            heading.spacing = 8.0
            let row = UIStackView(arrangedSubviews: [heading, slider])
            row.axis = .vertical
            row.spacing = 2.0
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 8.0, leading: 14.0, bottom: 5.0, trailing: 14.0)
            row.backgroundColor = UIColor.white.withAlphaComponent(0.06)
            row.layer.cornerRadius = 16.0
            row.layer.cornerCurve = .continuous
            controls.addArrangedSubview(row)
        }
        self.volumeSlider.value = clip.volume
        self.backgroundSlider.value = Float(1.0 - clip.backgroundOpacity)

        let actions = UIStackView()
        actions.distribution = .fillEqually
        actions.spacing = 8.0
        for (title, icon, selector, color) in [
            ("Сменить трек", "music.note.list", #selector(self.replacePressed), UIColor.systemBlue),
            ("Убрать музыку", "trash", #selector(self.removePressed), UIColor.systemRed)
        ] {
            let button = UIButton(type: .system)
            var configuration = UIButton.Configuration.tinted()
            configuration.title = title
            configuration.image = UIImage(systemName: icon)
            configuration.imagePadding = 6.0
            configuration.baseForegroundColor = color
            configuration.cornerStyle = .medium
            button.configuration = configuration
            button.addTarget(self, action: selector, for: .touchUpInside)
            actions.addArrangedSubview(button)
        }
        stack.addArrangedSubview(actions)
        self.playbackObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
            object: self.player.currentItem, queue: .main) { [weak self] _ in
                self?.stopPreview()
            }
        self.updateControls()
    }

    deinit {
        if let observer = self.lyricsTimeObserver { self.player.removeTimeObserver(observer) }
        if let playbackObserver = self.playbackObserver {
            NotificationCenter.default.removeObserver(playbackObserver)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        self.stopPreview()
        if self.isBeingDismissed || self.navigationController?.isBeingDismissed == true {
            self.closed?()
        }
    }

    private func loadLyrics() {
        guard self.lyricsLines.isEmpty else { return }
        guard let track = SidegramLyrics.Track(title: self.titleText, artist: self.artist, duration: self.trackDuration) else {
            self.lyricsStatus.text = "Для этого трека нет текста с таймкодами."
            return
        }
        self.lyricsStatus.text = "Ищем текст песни…"
        SidegramLyrics.fetch(track) { [weak self] result in
            guard let self else { return }
            if case let .success(lyrics) = result, let lines = lyrics.lines, !lines.isEmpty {
                self.lyricsLines = lines.map { .init(time: $0.time, text: $0.text) }
                self.lyricsStatus.text = nil
                self.lyricsPicker.setEnabled(true, forSegmentAt: 1)
                self.lyricsPicker.setEnabled(true, forSegmentAt: 2)
            } else if case .failure(.unavailable) = result {
                self.lyricsStatus.text = "Не удалось загрузить текст песни."
            } else {
                self.lyricsStatus.text = "Для этого трека нет текста с таймкодами."
            }
        }
    }

    @objc private func changeLyricsStyle() {
        switch self.lyricsPicker.selectedSegmentIndex {
        case 1:
            self.clip.lyrics = .init(style: .line, lines: self.lyricsLines)
        case 2:
            self.clip.lyrics = .init(style: .scrolling, lines: self.lyricsLines)
        default:
            self.clip.lyrics = nil
        }
        self.lyricsPreview.isHidden = self.clip.lyrics == nil
        self.refreshLyricsPreview(at: self.player.rate > 0 ? self.player.currentTime().seconds : self.clip.start, force: true)
    }

    private func refreshLyricsPreview(at time: Double, force: Bool = false) {
        guard let lyrics = self.clip.lyrics else { return }
        if force || self.lyricsRenderer?.lyrics != lyrics {
            self.lyricsRenderer = MediaEditorStoryLyricsRenderer(lyrics: lyrics)
        }
        let image = self.lyricsRenderer?.image(at: time, animated: !UIAccessibility.isReduceMotionEnabled)
        if self.lyricsPreview.image !== image {
            self.lyricsPreview.image = image
        }
    }

    private func updateControls(playing: Bool? = nil) {
        let playing = playing ?? (self.player.rate > 0.0)
        self.artwork.image = SidegramStoryMusicArtwork.image(title: self.titleText, artist: self.artist, cover: self.cover, opacity: self.clip.backgroundOpacity, playing: playing)
        self.previewButton.accessibilityLabel = playing ? "Пауза" : "Прослушать фрагмент"
        self.volumeLabel.text = "Громкость · \(Int((self.clip.volume * 100.0).rounded()))%"
        self.backgroundLabel.text = "Прозрачность фона · \(Int(((1.0 - self.clip.backgroundOpacity) * 100.0).rounded()))%"
    }

    @objc private func sliderChanged(_ slider: UISlider) {
        if slider === self.volumeSlider {
            self.clip.volume = slider.value
            self.player.volume = slider.value
        } else {
            self.clip.backgroundOpacity = CGFloat(1.0 - slider.value)
        }
        self.updateControls()
    }

    private func stopPreview() {
        self.previewGeneration += 1
        self.player.pause()
        self.updateControls(playing: false)
    }

    @objc private func togglePreview() {
        if self.player.rate > 0.0 {
            self.stopPreview()
            return
        }
        let start = CMTime(seconds: self.clip.start, preferredTimescale: 1000)
        self.previewGeneration += 1
        let generation = self.previewGeneration
        self.player.volume = self.clip.volume
        self.player.currentItem?.forwardPlaybackEndTime = CMTime(seconds: self.clip.start + self.clip.duration, preferredTimescale: 1000)
        self.player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            DispatchQueue.main.async {
                guard let self, finished, self.previewGeneration == generation else { return }
                self.player.play()
                self.updateControls(playing: true)
            }
        }
    }

    @objc private func cancelPressed() { self.dismiss(animated: true) }
    @objc private func applyPressed() {
        let clip = self.clip
        let apply = self.apply
        self.dismiss(animated: true) { apply?(clip) }
    }
    @objc private func replacePressed() {
        let replace = self.replace
        self.dismiss(animated: true) { replace?() }
    }
    @objc private func removePressed() {
        let remove = self.remove
        self.dismiss(animated: true) { remove?() }
    }
}
