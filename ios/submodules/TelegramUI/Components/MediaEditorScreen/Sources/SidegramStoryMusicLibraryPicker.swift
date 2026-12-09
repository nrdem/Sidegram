import UIKit
import TelegramCore

final class SidegramStoryMusicLibraryPicker: UITableViewController {
    private let tracks: [FileMediaReference]
    private var didSelectTrack = false
    var selected: ((FileMediaReference) -> Void)?
    var cancelled: (() -> Void)?

    init(tracks: [FileMediaReference]) {
        self.tracks = tracks
        super.init(style: .insetGrouped)
        self.title = "Музыка Sidegram"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(self.close))
        if self.tracks.isEmpty {
            let emptyLabel = UILabel()
            emptyLabel.text = "Сохранённых треков пока нет"
            emptyLabel.textAlignment = .center
            emptyLabel.textColor = .secondaryLabel
            emptyLabel.font = .preferredFont(forTextStyle: .body)
            self.tableView.backgroundView = emptyLabel
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if !self.didSelectTrack, self.isBeingDismissed || self.navigationController?.isBeingDismissed == true {
            self.cancelled?()
        }
    }

    @objc private func close() {
        self.dismiss(animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.tracks.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "Track") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "Track")
        let file = self.tracks[indexPath.row].media
        var title = file.fileName ?? "Аудио"
        var artist: String?
        for attribute in file.attributes {
            if case let .Audio(_, _, audioTitle, performer, _) = attribute {
                title = audioTitle.flatMap { $0.isEmpty ? nil : $0 } ?? title
                artist = performer
                break
            }
        }
        var content = UIListContentConfiguration.subtitleCell()
        content.image = UIImage(systemName: "music.note")
        content.imageProperties.tintColor = .systemBlue
        content.text = title
        content.secondaryText = artist
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard !self.didSelectTrack else { return }
        self.didSelectTrack = true
        let track = self.tracks[indexPath.row]
        let selected = self.selected
        self.dismiss(animated: true) { selected?(track) }
    }
}
