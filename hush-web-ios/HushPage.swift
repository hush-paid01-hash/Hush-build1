import UIKit
import WebKit

final class HushPage: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, UITextFieldDelegate {
    let initial: URL
    let temporary: Bool
    let dataStore: WKWebsiteDataStore
    var finished: ((URL?) -> Void)?
    private var page: WKWebView!
    private let address = UITextField()
    private let hostLabel = UILabel()
    private let statusLabel = UILabel()
    private let progress = UIProgressView(progressViewStyle: .bar)
    private var progressObservation: NSKeyValueObservation?
    private var back: UIButton!, forward: UIButton!, shield: UIButton!
    private var lastCommitted: URL?
    private var contentRule: WKContentRuleList?
    private var protectionOn = true
    private let downloads: HushDownloadStore
    private var activeDownloads: [ObjectIdentifier: WKDownload] = [:]
    private var destinations: [ObjectIdentifier: URL] = [:]

    init(initial: URL, temporary: Bool, store: WKWebsiteDataStore) {
        self.initial = initial; self.temporary = temporary; self.dataStore = store
        self.downloads = HushDownloadStore(temporary: temporary)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("unsupported") }

    private func button(_ symbol: String, _ label: String, _ selector: Selector) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: symbol), for: .normal)
        b.accessibilityLabel = label
        b.tintColor = .label
        b.addTarget(self, action: selector, for: .touchUpInside)
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return b
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        page = WKWebView(frame: .zero, configuration: config)
        page.navigationDelegate = self; page.uiDelegate = self
        page.allowsBackForwardNavigationGestures = true
        page.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(page)

        hostLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        hostLabel.textColor = .secondaryLabel
        hostLabel.textAlignment = .center
        hostLabel.text = initial.host
        hostLabel.lineBreakMode = .byTruncatingMiddle
        hostLabel.accessibilityLabel = "Current website"
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        statusLabel.text = "Preparing tracker protection…"

        address.borderStyle = .roundedRect; address.font = .systemFont(ofSize: 15)
        address.autocapitalizationType = .none; address.autocorrectionType = .no
        address.keyboardType = .URL; address.returnKeyType = .go
        address.clearButtonMode = .whileEditing; address.delegate = self
        address.text = initial.absoluteString
        address.accessibilityLabel = "Search or enter website"
        address.heightAnchor.constraint(equalToConstant: 40).isActive = true

        back = button("chevron.left", "Back", #selector(goBack))
        forward = button("chevron.right", "Forward", #selector(goForward))
        shield = button("shield", "Tracker protection", #selector(toggleProtection))
        let toolbar = UIStackView(arrangedSubviews: [
            back, forward, button("house", "HUSH start page", #selector(done)),
            button("arrow.clockwise", "Reload", #selector(reload)), shield,
            button("arrow.down.circle", "Downloads", #selector(showDownloads)),
            button("lock.shield", "HUSH VPN", #selector(showVPN))
        ])
        toolbar.axis = .horizontal; toolbar.distribution = .fillEqually
        let chrome = UIStackView(arrangedSubviews: [hostLabel, progress, address, toolbar, statusLabel])
        chrome.axis = .vertical; chrome.spacing = 4
        chrome.isLayoutMarginsRelativeArrangement = true
        chrome.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 3, trailing: 12)
        chrome.backgroundColor = .secondarySystemBackground
        chrome.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chrome)
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            page.bottomAnchor.constraint(equalTo: chrome.topAnchor),
            page.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            chrome.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chrome.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            chrome.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        ])
        progressObservation = page.observe(\.estimatedProgress, options: [.new]) { [weak self] _, change in
            DispatchQueue.main.async { self?.progress.progress = Float(change.newValue ?? 0) }
        }
        update()
        if let rules = HushPolicy.rules() {
            WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "HUSH-TrackerRules-v08", encodedContentRuleList: rules) { [weak self] rule, _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.contentRule = rule
                    if let rule = rule { self.page.configuration.userContentController.add(rule) }
                    self.protectionOn = rule != nil
                    self.status(self.protectionOn ? "Tracker protection on" : "Tracker protection unavailable")
                    self.go(self.initial)
                }
            }
        } else { protectionOn = false; status("Tracker protection unavailable"); go(initial) }
    }

    private func status(_ text: String) { statusLabel.text = HushProxyStore.enabled ? "Proxy configured · " + text : text }
    private func go(_ url: URL) {
        let target = protectionOn ? HushPolicy.clean(url) : url
        guard !protectionOn || !HushPolicy.isTracker(target) else { status("Known tracker blocked"); return }
        page.load(URLRequest(url: target)); update()
    }
    @objc private func toggleProtection() {
        guard let rule = contentRule else { status("Tracker protection unavailable"); return }
        let alert = UIAlertController(title: protectionOn ? "Relax tracker blocking?" : "Enable tracker blocking?", message: "Applies only to this browser view. External app links stay blocked.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: protectionOn ? "Relax" : "Enable", style: .default) { [weak self] _ in
            guard let self = self else { return }
            self.protectionOn.toggle()
            if self.protectionOn { self.page.configuration.userContentController.add(rule) }
            else { self.page.configuration.userContentController.remove(rule) }
            self.status(self.protectionOn ? "Tracker protection on" : "Tracker protection relaxed")
            self.page.reload()
        })
        present(alert, animated: true)
    }
    private func safeHistory(_ url: URL?) -> URL? {
        guard let url = url, var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let sensitive = Set(["token","auth","code","access_token","refresh_token","id_token","signature","sig","password"])
        if c.queryItems?.contains(where: { sensitive.contains($0.name.lowercased()) || $0.name.lowercased().hasPrefix("x-amz-") || $0.name.lowercased().hasPrefix("x-goog-") }) == true { c.query = nil }
        // Fragments can contain OAuth tokens; never store them in HUSH's address history.
        c.fragment = nil
        return c.url
    }
    @objc private func done() {
        if !activeDownloads.isEmpty {
            let a = UIAlertController(title: "Downloads in progress", message: "Wait for them to finish or cancel the active downloads before returning.", preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Keep downloading", style: .cancel))
            a.addAction(UIAlertAction(title: "Cancel downloads", style: .destructive) { [weak self] _ in
                guard let self = self else { return }
                for download in self.activeDownloads.values { download.cancel { _ in } }
                for file in self.destinations.values { self.downloads.remove(file) }
                self.activeDownloads.removeAll(); self.destinations.removeAll(); self.close()
            })
            present(a, animated: true); return
        }
        close()
    }
    private func close() {
        let last = safeHistory(lastCommitted)
        let callback = finished
        downloads.clearTemporary()
        dismiss(animated: true) { callback?(last) }
    }
    @objc private func reload() { page.reload() }
    @objc private func goBack() { if page.canGoBack { page.goBack() } }
    @objc private func goForward() { if page.canGoForward { page.goForward() } }
    @objc private func showVPN() { HushVPN.show(from: self) }
    @objc private func showDownloads() {
        let list = HushDownloadsList(store: downloads, pending: Set(destinations.values))
        present(UINavigationController(rootViewController: list), animated: true)
    }
    private func update() {
        back?.isEnabled = page.canGoBack
        forward?.isEnabled = page.canGoForward
        if let host = page.url?.host { hostLabel.text = (temporary ? "Temporary · " : "") + host }
    }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let raw = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return false }
        if let url = httpsURL(raw) ?? (!raw.contains(" ") && raw.contains(".") && !raw.contains("://") ? httpsURL("https://" + raw) : nil) { go(url) }
        else if raw.contains("://") { status("Only HTTPS addresses are supported") }
        else { var c = URLComponents(string: "https://duckduckgo.com/")!; c.queryItems = [URLQueryItem(name:"q",value:raw)]; if let url = c.url { go(url) } }
        textField.resignFirstResponder(); return true
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let raw = action.request.url?.absoluteString else { decisionHandler(.cancel); return }
        if action.shouldPerformDownload, let scheme = action.request.url?.scheme?.lowercased(), ["https","blob"].contains(scheme) { decisionHandler(.download); return }
        if let url = httpsURL(raw) {
            if protectionOn && HushPolicy.isTracker(url) { status("Known tracker blocked"); decisionHandler(.cancel); return }
            decisionHandler(.allow)
        } else if action.targetFrame?.isMainFrame == false && raw == "about:blank" { decisionHandler(.allow) }
        else { if action.targetFrame?.isMainFrame != false { status("External app or non-HTTPS link blocked") }; decisionHandler(.cancel) }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard navigationResponse.response.url?.scheme?.lowercased() == "https" else { decisionHandler(.cancel); return }
        if navigationResponse.canShowMIMEType { decisionHandler(.allow) } else { decisionHandler(.download) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, let raw = action.request.url?.absoluteString, httpsURL(raw) != nil { webView.load(action.request) }
        return nil
    }
    func webView(_ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo, completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) { completionHandler(nil) }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let url = webView.url, httpsURL(url.absoluteString) != nil { lastCommitted = url; address.text = url.absoluteString }
        update()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { update(); status(protectionOn ? "Tracker protection on" : "Tracker protection off") }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        update(); if (error as NSError).code != NSURLErrorCancelled { status("Page could not load. Check your connection or reload.") }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { status("Page paused. Tap Reload to restore it."); update() }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { register(download) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { register(download) }
    private func register(_ download: WKDownload) {
        activeDownloads[ObjectIdentifier(download)] = download; download.delegate = self
    }
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let id = ObjectIdentifier(download)
        let name = HushDownloadStore.safeName(suggestedFilename)
        let message = temporary ? "Temporary downloads are removed when you return to HUSH. Save a copy only if you choose." : "The file will be stored in HUSH. Open Downloads to save or share it."
        let a = UIAlertController(title: "Download " + name + "?", message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.activeDownloads.removeValue(forKey: id); completionHandler(nil) })
        a.addAction(UIAlertAction(title: "Download", style: .default) { [weak self] _ in
            guard let self = self else { completionHandler(nil); return }
            guard let dest = try? self.downloads.destination(name) else { self.activeDownloads.removeValue(forKey: id); self.status("Cannot save download"); completionHandler(nil); return }
            self.destinations[id] = dest; self.status("Downloading…"); completionHandler(dest)
        })
        if presentedViewController == nil { present(a, animated: true) } else { activeDownloads.removeValue(forKey:id); completionHandler(nil) }
    }
    func downloadDidFinish(_ download: WKDownload) {
        let id = ObjectIdentifier(download)
        activeDownloads.removeValue(forKey: id)
        if let file = destinations.removeValue(forKey: id) {
            do { try downloads.complete(file); status("Download complete · Open Downloads") }
            catch { downloads.remove(file); status("Downloaded file could not be saved") }
        }
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let id = ObjectIdentifier(download)
        if let file = destinations.removeValue(forKey: id) { downloads.remove(file) }
        activeDownloads.removeValue(forKey:id); status("Download did not complete")
    }
    func download(_ download: WKDownload, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, decisionHandler: @escaping (WKDownload.RedirectPolicy) -> Void) {
        decisionHandler(request.url?.scheme?.lowercased() == "https" ? .allow : .cancel)
    }
}
