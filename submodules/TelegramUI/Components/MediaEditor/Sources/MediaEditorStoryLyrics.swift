import Foundation
import UIKit

public struct MediaEditorStoryLyrics: Codable, Equatable {
    public enum Style: String, Codable {
        case line, scrolling
    }

    public struct Line: Codable, Equatable {
        public let time: Double
        public let text: String

        public init(time: Double, text: String) {
            self.time = time
            self.text = text
        }
    }

    public static let size = CGSize(width: 268, height: 156)
    public let style: Style
    public let lines: [Line]

    public init(style: Style, lines: [Line]) {
        self.style = style
        var cues: [Line] = []
        let ordered = lines.enumerated().filter { $0.element.time.isFinite }.sorted {
            if $0.element.time == $1.element.time { return $0.offset < $1.offset }
            return $0.element.time < $1.element.time
        }
        for (_, line) in ordered {
            if let previous = cues.last, previous.time == line.time {
                let text = [previous.text, line.text].filter { !$0.isEmpty }.joined(separator: "\n")
                cues[cues.count - 1] = Line(time: line.time, text: text)
            } else {
                cues.append(line)
            }
        }
        self.lines = cues
    }

    fileprivate func cueIndex(at position: Double) -> Int? {
        var lower = 0
        var upper = self.lines.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if self.lines[middle].time <= position {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower > 0 ? lower - 1 : nil
    }

    public func image(at index: Int?) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: Self.size, format: format).image { renderer in
            guard let index, self.lines.indices.contains(index) else { return }
            let scrolling = self.style == .scrolling
            let inset: CGFloat = scrolling ? 8 : 12
            let width = Self.size.width - inset * 2
            let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
            let offsets = scrolling ? -2...2 : 0...0
            let rows = offsets.map { offset -> (text: NSAttributedString, height: CGFloat, slot: CGFloat) in
                let lineIndex = index + offset
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = scrolling ? .center : .left
                paragraph.lineBreakMode = .byWordWrapping
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: scrolling
                        ? UIFont.systemFont(ofSize: offset == 0 ? 16 : 13, weight: offset == 0 ? .bold : .medium)
                        : UIFont.systemFont(ofSize: 24, weight: .heavy),
                    .foregroundColor: UIColor.white.withAlphaComponent(offset == 0 ? 1 : abs(offset) == 1 ? 0.62 : 0.42),
                    .paragraphStyle: paragraph,
                    .shadow: Self.shadow()
                ]
                let text = NSAttributedString(string: self.lines.indices.contains(lineIndex) ? self.lines[lineIndex].text : "", attributes: attributes)
                let height = ceil(text.boundingRect(
                    with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
                    options: options, context: nil
                ).height)
                return (text, height, scrolling ? max(24, height + 4) : height)
            }
            let height = rows.reduce(CGFloat.zero) { $0 + $1.slot }
            guard height > 0 else { return }
            // Fit the wrapped rows within the fixed story entity and leave room for their transition.
            let scale = min(1, (Self.size.height - 28) / height)
            renderer.cgContext.saveGState()
            renderer.cgContext.translateBy(
                x: scrolling ? (Self.size.width - width * scale) / 2 : inset,
                y: scrolling ? (Self.size.height - height * scale) / 2 : 12
            )
            renderer.cgContext.scaleBy(x: scale, y: scale)
            var y: CGFloat = 0
            for row in rows {
                row.text.draw(
                    with: CGRect(x: 0, y: y + (row.slot - row.height) / 2, width: width, height: row.height),
                    options: options, context: nil
                )
                y += row.slot
            }
            renderer.cgContext.restoreGState()
        }
    }

    public static func sourcePosition(values: MediaEditorValues, position: Double, hasVideo: Bool) -> Double? {
        guard let track = values.audioTrack else { return nil }
        let offset = values.audioTrackOffset ?? 0
        let range = values.audioTrackTrimRange ?? (0..<min(15, track.duration))
        let sourceStart = range.lowerBound + max(0, offset)
        if !hasVideo {
            return position >= sourceStart && position < min(track.duration, range.upperBound + max(0, offset)) ? position : nil
        }
        let insertion = range.lowerBound - min(0, offset)
        let elapsed = position - insertion
        let sourcePosition = sourceStart + elapsed
        return elapsed >= 0 && elapsed < range.upperBound - range.lowerBound && sourcePosition < track.duration ? sourcePosition : nil
    }

    private static func shadow() -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.65)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = CGSize(width: 0, height: 1)
        return shadow
    }
}


public final class MediaEditorStoryLyricsRenderer {
    public let lyrics: MediaEditorStoryLyrics
    private var cue: Int?
    private var currentImage: UIImage?
    private var previousImage: UIImage?
    private let renderer: UIGraphicsImageRenderer

    public init(lyrics: MediaEditorStoryLyrics) {
        self.lyrics = lyrics
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        self.renderer = UIGraphicsImageRenderer(size: MediaEditorStoryLyrics.size, format: format)
    }

    public func image(at position: Double?, animated: Bool = true) -> UIImage? {
        guard let position, position.isFinite, let index = self.lyrics.cueIndex(at: position) else { return nil }
        if self.cue != index {
            let previousIndex = index - 1
            self.previousImage = self.cue == previousIndex ? self.currentImage : self.renderLine(at: previousIndex)
            self.currentImage = self.renderLine(at: index)
            self.cue = index
        }

        let start = self.lyrics.lines[index].time
        let next = index + 1
        let duration = self.lyrics.lines.indices.contains(next)
            ? min(0.30, (self.lyrics.lines[next].time - start) * 0.8)
            : 0.30
        let elapsed = position - start
        guard animated, duration > 0, elapsed < duration,
              self.currentImage != nil || self.previousImage != nil else { return self.currentImage }

        let fraction = CGFloat(max(0, elapsed / duration))
        let progress = fraction * fraction * (3 - 2 * fraction)
        let travel: CGFloat = self.lyrics.style == .scrolling ? 12 : 8
        return self.renderer.image { _ in
            self.previousImage?.draw(at: CGPoint(x: 0, y: -travel * progress), blendMode: .normal, alpha: 1 - progress)
            self.currentImage?.draw(at: CGPoint(x: 0, y: travel * (1 - progress)), blendMode: .normal, alpha: progress)
        }
    }

    private func renderLine(at index: Int) -> UIImage? {
        guard self.lyrics.lines.indices.contains(index), !self.lyrics.lines[index].text.isEmpty else { return nil }
        return self.lyrics.image(at: index)
    }
}
