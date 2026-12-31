import UIKit

final class HushDownloadStore {
    let folder: URL
    let temporary: Bool
    init(temporary: Bool) {
        self.temporary = temporary
        let fm = FileManager.default
        if temporary { folder = fm.temporaryDirectory.appendingPathComponent("HUSH-" + UUID().uuidString, isDirectory: true) }
        else { folder = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HUSHDownloads", isDirectory: true) }
    }
    func prepare() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete]) }
    static func safeName(_ raw: String) -> String {
        let trimmed = (raw as NSString).lastPathComponent
        let forbidden = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let clean = trimmed.components(separatedBy: forbidden).joined(separator: "_").trimmingCharacters(in: .whitespacesAndNewlines)
        let bounded = String(clean.prefix(100))
        return bounded.isEmpty || bounded.hasPrefix(".") ? "download" : bounded
    }
    func destination(_ suggested: String) throws -> URL {
        try prepare()
        let unique = folder.appendingPathComponent(".pending-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: unique, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
        return unique.appendingPathComponent(Self.safeName(suggested))
    }
    func files() -> [URL] {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return dirs.flatMap { (try? fm.contentsOfDirectory(at: $0, includingPropertiesForKeys: [.isRegularFileKey,.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? [] }.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
    }
    func complete(_ file: URL) throws {
        let current = file.deletingLastPathComponent()
        guard current.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: file.path)
        let final = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.moveItem(at: current, to: final)
    }
    func remove(_ file: URL) { guard file.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path else { return }; try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    func clearTemporary() { if temporary { try? FileManager.default.removeItem(at: folder) } }
}

final class HushDownloadsList: UITableViewController {
    let store: HushDownloadStore
    var entries = [URL]()
    let pending: Set<URL>
    init(store: HushDownloadStore, pending: Set<URL>) {
        self.store = store; self.pending = pending
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("unsupported") }
    override func viewDidLoad() { super.viewDidLoad(); title = store.temporary ? "Temporary downloads" : "Downloads"
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "File")
        reload()
    }
    @objc func close() { dismiss(animated: true) }
    func reload() { entries = store.files().filter { !pending.contains($0) }; tableView.reloadData() }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { entries.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { entries.isEmpty ? "No completed downloads" : "Tap to save or share · Swipe to delete" }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "File", for: indexPath)
        var content = cell.defaultContentConfiguration()
        let file = entries[indexPath.row]; content.text = file.lastPathComponent
        if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize { content.secondaryText = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file) }
        content.image = UIImage(systemName: "doc"); cell.contentConfiguration = content; return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        present(UIActivityViewController(activityItems: [entries[indexPath.row]], applicationActivities: nil), animated: true)
    }
    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }; let file = entries[indexPath.row]
        let a = UIAlertController(title: "Delete download?", message: file.lastPathComponent, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        a.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in self?.store.remove(file); self?.reload() })
        present(a, animated: true)
    }
}
