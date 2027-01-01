import UIKit
import WebKit

struct HushTypography {
    static let sizes = [80,100,115,125,150,175,200]
    static let fonts = [("original","Website default"),("system","System"),("sans","Sans Serif"),("serif","Serif"),("rounded","Rounded"),("mono","Monospace")]
    var size: Int
    var font: String
    init(size: Int = 100, font: String = "original") {
        self.size = Self.sizes.contains(size) ? size : 100
        self.font = Self.fonts.contains(where: { $0.0 == font }) ? font : "original"
    }
    var command: String { "hushApplyTypography(" + String(size) + ",'" + font + "')" }
    var fontLabel: String { Self.fonts.first(where: { $0.0 == font })?.1 ?? "Website default" }
    static var source: String? {
        guard let path = Bundle.main.url(forResource:"website-typography",withExtension:"js",subdirectory:"Web") else { return nil }
        return try? String(contentsOf:path,encoding:.utf8)
    }
}

final class HushPage: UIViewController, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, UITextFieldDelegate {
    let initial: URL
    let temporary: Bool
    let dataStore: WKWebsiteDataStore
    var finished: ((URL?, String?) -> Void)?
    private var returnPanel: String?
    var bookmarkPage: ((URL, @escaping (String) -> Void) -> Void)?
    private var pageTools: UIButton!
    private var findQuery = ""
    private var desktopMode = false
    var typography = HushTypography()
    var typographyChanged: ((HushTypography) -> Void)?
    private let typographyWorld = WKContentWorld.world(name: "HUSH.Typography")
    private var page: WKWebView!
    private let address = UITextField()
    private let hostLabel = UILabel()
    private let statusLabel = UILabel()
    private let progress = UIProgressView(progressViewStyle: .bar)
    private var progressObservation: NSKeyValueObservation?
    private var back: UIButton!, forward: UIButton!, shield: UIButton!
    private var lastCommitted: URL?
    private var loadStarted = Date()
    private var mainHTTPStatus: Int?
    private var loadError: String?
    private var loadPhase = "Preparing"
    private let diagnosticWorld = WKContentWorld.world(name: "HUSH.PageHealth")
    private var configuredProxy: HushProxySettings?

    // Local-only resource counters, in a separate JavaScript world. No cookies,
    // credentials, page content, full URLs, analytics or additional requests.
    static let diagnosticScript = #"""
    (() => {
      const failed = Object.create(null);
      let errors = 0, overflow = 0;
      window.addEventListener("error", event => {
        const target = event.target;
        if (target && ["SCRIPT","LINK","IMG"].includes(target.tagName)) {
          try {
            const u = new URL(target.src || target.href, document.baseURI);
            if (u.protocol !== "https:" || !u.hostname) return;
            const key = target.tagName.toLowerCase() + " " + u.hostname;
            if (Object.hasOwn(failed, key) || Object.keys(failed).length < 12) {
              failed[key] = Math.min((failed[key] || 0) + 1, 999);
            } else { overflow = Math.min(overflow + 1, 999); }
          } catch (_) {}
        } else { errors = Math.min(errors + 1, 999); }
      }, true);
      window.addEventListener("unhandledrejection", () => {
        errors = Math.min(errors + 1, 999);
      });
      globalThis.hushPageHealth = () => ({
        state: document.readyState, errors, overflow, failed: {...failed}
      });
    })();
    """#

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
        installScripts(config.userContentController)
        if HushProxyStore.enabled { configuredProxy = try? HushProxyStore.read() }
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
        statusLabel.numberOfLines = 3
        statusLabel.text = "Preparing tracker protection…"
        statusLabel.isUserInteractionEnabled = true
        statusLabel.isAccessibilityElement = true
        statusLabel.accessibilityTraits = .button
        statusLabel.accessibilityHint = "Tap for page diagnostics"
        statusLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(showDiagnostics)))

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
        let home = button("house.fill", "HUSH start page", #selector(done))
        var homeStyle = UIButton.Configuration.tinted()
        homeStyle.image = UIImage(systemName:"house.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:20,weight:.semibold))
        homeStyle.baseForegroundColor = .systemTeal
        homeStyle.cornerStyle = .large
        home.configuration = homeStyle
        home.accessibilityIdentifier = "HUSHHomeButton"
        pageTools = button("ellipsis.circle", "Page tools", #selector(showPageTools))
        pageTools.accessibilityIdentifier = "HUSHPageTools"
        let toolbar = UIStackView(arrangedSubviews: [
            back, forward, home,
            button("arrow.clockwise", "Reload", #selector(reload)), shield,
            button("arrow.down.circle", "Downloads", #selector(showDownloads)), pageTools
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

    private func installScripts(_ controller: WKUserContentController) {
        controller.removeAllUserScripts()
        controller.addUserScript(WKUserScript(source:Self.diagnosticScript,injectionTime:.atDocumentStart,forMainFrameOnly:true,in:diagnosticWorld))
        if let source = HushTypography.source {
            controller.addUserScript(WKUserScript(source:source + "\n" + typography.command,injectionTime:.atDocumentEnd,forMainFrameOnly:true,in:typographyWorld))
        }
    }
    private func setTypography(_ value: HushTypography) {
        typography = value
        installScripts(page.configuration.userContentController)
        page.evaluateJavaScript("typeof hushApplyTypography === 'function' ? " + typography.command + " : null",in:nil,in:typographyWorld) { [weak self] result in
            if case .failure = result { self?.status("Text settings saved for upcoming pages") }
            else { self?.status("Text size " + String(value.size) + "% · " + value.fontLabel) }
        }
        if !temporary { typographyChanged?(value) }
    }
    private func showTypography() {
        let a = UIAlertController(title:"Text & fonts",message:"Change website text only. Some sites use custom fonts or rendering.",preferredStyle:.actionSheet)
        a.addAction(UIAlertAction(title:"Text size · " + String(typography.size) + "%",style:.default){ [weak self] _ in self?.showTextSize() })
        a.addAction(UIAlertAction(title:"Font · " + typography.fontLabel,style:.default){ [weak self] _ in self?.showFonts() })
        a.addAction(UIAlertAction(title:"Reset to website default",style:.default){ [weak self] _ in self?.setTypography(HushTypography()) })
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.popoverPresentationController?.sourceView=pageTools
        a.popoverPresentationController?.sourceRect=pageTools.bounds
        present(a,animated:true)
    }
    private func showTextSize() {
        let a = UIAlertController(title:"Website text size",message:"Current: " + String(typography.size) + "%",preferredStyle:.actionSheet)
        for value in HushTypography.sizes {
            a.addAction(UIAlertAction(title:String(value) + "%",style:.default){ [weak self] _ in
                guard let self = self else { return }
                self.setTypography(HushTypography(size:value,font:self.typography.font))
            })
        }
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.popoverPresentationController?.sourceView=pageTools
        a.popoverPresentationController?.sourceRect=pageTools.bounds
        present(a,animated:true)
    }
    private func showFonts() {
        let a = UIAlertController(title:"Website font",message:"Current: " + typography.fontLabel,preferredStyle:.actionSheet)
        for (key,label) in HushTypography.fonts {
            a.addAction(UIAlertAction(title:label,style:.default){ [weak self] _ in
                guard let self = self else { return }
                self.setTypography(HushTypography(size:self.typography.size,font:key))
            })
        }
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.popoverPresentationController?.sourceView=pageTools
        a.popoverPresentationController?.sourceRect=pageTools.bounds
        present(a,animated:true)
    }
    private func status(_ text: String) {
        statusLabel.text = (configuredProxy != nil ? "Proxy configured · " : "") + text + "\nTap for page diagnostics"
    }

    @objc private func showDiagnostics() {
        let snapshot = "Route: " + (configuredProxy != nil ? "Proxy configured, no direct fallback" : "System network") +
            "\nTrackers: " + (protectionOn ? "Blocking on" : "Relaxed") +
            "\nMain page: " + loadPhase +
            "\nHTTP: " + (mainHTTPStatus.map { String($0) } ?? "No response") +
            "\nTime: " + String(max(0, Int(Date().timeIntervalSince(loadStarted)))) + " seconds" +
            (loadError.map { "\nError: " + $0 } ?? "")
        page.evaluateJavaScript("typeof hushPageHealth === 'function' ? hushPageHealth() : null", in: nil, in: diagnosticWorld) { [weak self] result in
            guard let self = self, self.presentedViewController == nil else { return }
            var report = snapshot
            if case let .success(value) = result, let data = value as? [String:Any] {
                let ready = data["state"] as? String ?? "Unknown"
                let count = data["errors"] as? Int ?? 0
                report += "\nDocument: " + ready + "\nScript errors: " + String(count)
                if let failed = data["failed"] as? [String:Int], !failed.isEmpty {
                    report += "\nFailed resources (host and count):\n" + failed.keys.sorted().map { $0 + ": " + String(failed[$0] ?? 0) }.joined(separator: "\n")
                    if let more = data["overflow"] as? Int, more > 0 { report += "\nOther resource errors: " + String(more) }
                } else { report += "\nNo resource load errors observed." }
            } else { report += "\nDocument diagnostics unavailable." }
            report += "\n\nA completed document may still be waiting for scripts or a website response. Resource errors may also include blocked trackers. Retry checks the origin without changing your proxy or cookies."
            let alert = UIAlertController(title:"Page diagnostics", message:report, preferredStyle:.alert)
            alert.addAction(UIAlertAction(title:"Close",style:.cancel))
            alert.addAction(UIAlertAction(title:"Copy report",style:.default) { _ in UIPasteboard.general.string = report })
            alert.addAction(UIAlertAction(title:"Retry from origin",style:.default) { [weak self] _ in self?.reload() })
            self.present(alert,animated:true)
        }
    }

    // Handle only authentication for the exact configured proxy. Never pass
    // proxy credentials to websites or override TLS certificate validation.
    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.proxyType != nil else { completionHandler(.performDefaultHandling,nil); return }
        guard let s = configuredProxy,
              space.host.caseInsensitiveCompare(s.host) == .orderedSame,
              space.port == Int(s.port),
              [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodDefault].contains(space.authenticationMethod) else {
            completionHandler(.performDefaultHandling,nil); return
        }
        guard challenge.previousFailureCount == 0, !s.username.isEmpty else {
            loadError = "Proxy authentication rejected"; status("Proxy authentication rejected")
            completionHandler(.cancelAuthenticationChallenge,nil); return
        }
        completionHandler(.useCredential, URLCredential(user:s.username,password:s.password,persistence:.none))
    }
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
            self.reload()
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
    private func openHomePanel(_ panel:String) {
        guard activeDownloads.isEmpty else { status("Finish active downloads before opening "+panel); return }
        returnPanel = panel
        close()
    }
    private func close() {
        let last = safeHistory(lastCommitted)
        let callback = finished
        let panel = returnPanel
        downloads.clearTemporary()
        dismiss(animated: true) { callback?(last,panel) }
    }
    @objc private func reload() { if page.reloadFromOrigin() == nil { go(lastCommitted ?? initial) } }
    @objc private func goBack() { if page.canGoBack { page.goBack() } }
    @objc private func goForward() { if page.canGoForward { page.goForward() } }
    @objc private func showVPN() { HushVPN.show(from: self) }

    @objc private func showPageTools() {
        let sheet = UIAlertController(title:"Page tools", message:temporary ? "Temporary browser · Page changes stay in this view" : "Browse, organize and customize this page", preferredStyle:.actionSheet)
        sheet.addAction(UIAlertAction(title:"Find on page",style:.default) { [weak self] _ in self?.showFind() })
        sheet.addAction(UIAlertAction(title:"Text & fonts",style:.default) { [weak self] _ in self?.showTypography() })
        sheet.addAction(UIAlertAction(title:"Page zoom · "+String(Int(page.pageZoom*100))+"%",style:.default) { [weak self] _ in self?.showZoom() })
        sheet.addAction(UIAlertAction(title:desktopMode ? "Request mobile website" : "Request desktop website",style:.default) { [weak self] _ in
            guard let self = self else { return }
            self.desktopMode.toggle()
            self.go(self.lastCommitted ?? self.initial)
        })
        if page.isLoading { sheet.addAction(UIAlertAction(title:"Stop loading",style:.default) { [weak self] _ in self?.page.stopLoading(); self?.status("Loading stopped") }) }
        if !temporary, bookmarkPage != nil, lastCommitted != nil {
            sheet.addAction(UIAlertAction(title:"Add bookmark",style:.default) { [weak self] _ in
                guard let self = self, let url = self.safeHistory(self.lastCommitted) else { return }
                self.bookmarkPage?(url) { [weak self] result in self?.status(result) }
            })
        }
        if let url = safeHistory(lastCommitted) {
            sheet.addAction(UIAlertAction(title:"Copy website link",style:.default) { [weak self] _ in
                UIPasteboard.general.url = url; self?.status("Website link copied")
            })
            sheet.addAction(UIAlertAction(title:"Share website link",style:.default) { [weak self] _ in
                guard let self = self else { return }
                let share = UIActivityViewController(activityItems:[url],applicationActivities:nil)
                share.popoverPresentationController?.sourceView = self.pageTools
                self.present(share,animated:true)
            })
        }
        for (label,panel) in [("Bookmarks","bookmarks"),("History","history"),("Settings","settings")] {
            sheet.addAction(UIAlertAction(title:label,style:.default) { [weak self] _ in self?.openHomePanel(panel) })
        }
        sheet.addAction(UIAlertAction(title:"Page diagnostics",style:.default) { [weak self] _ in self?.showDiagnostics() })
        sheet.addAction(UIAlertAction(title:"HUSH VPN",style:.default) { [weak self] _ in self?.showVPN() })
        sheet.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        sheet.popoverPresentationController?.sourceView = pageTools
        sheet.popoverPresentationController?.sourceRect = pageTools.bounds
        present(sheet,animated:true)
    }

    private func showFind() {
        let a = UIAlertController(title:"Find on page",message:"Search visible website content.",preferredStyle:.alert)
        a.addTextField { [weak self] field in field.placeholder = "Find text"; field.text = self?.findQuery; field.returnKeyType = .search }
        for (label,backwards) in [("Next match",false),("Previous match",true)] {
            a.addAction(UIAlertAction(title:label,style:.default) { [weak self,weak a] _ in
                guard let self = self, let raw = a?.textFields?.first?.text else { return }
                let query = String(raw.trimmingCharacters(in:.whitespacesAndNewlines).prefix(256))
                guard !query.isEmpty else { return }
                self.findQuery = query
                let config = WKFindConfiguration(); config.backwards = backwards; config.wraps = true
                self.page.find(query,configuration:config) { [weak self] result in
                    self?.status(result.matchFound ? "Text match found · Open Page tools to find again" : "Text not found")
                }
            })
        }
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        present(a,animated:true)
    }

    private func setZoom(_ value:CGFloat) { page.pageZoom = min(2.0,max(0.75,value)); status("Page zoom "+String(Int(page.pageZoom*100))+"%") }
    private func showZoom() {
        let a = UIAlertController(title:"Page zoom",message:"Current size: "+String(Int(page.pageZoom*100))+"%",preferredStyle:.actionSheet)
        for (label,value) in [("75%",CGFloat(0.75)),("100% · Normal",CGFloat(1.0)),("125%",CGFloat(1.25)),("150%",CGFloat(1.5)),("200%",CGFloat(2.0))] {
            a.addAction(UIAlertAction(title:label,style:.default) { [weak self] _ in self?.setZoom(value) })
        }
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.popoverPresentationController?.sourceView = pageTools
        a.popoverPresentationController?.sourceRect = pageTools.bounds
        present(a,animated:true)
    }
#if HUSH_SMOKE_TEST
    var typographyInstalled: Bool { page.configuration.userContentController.userScripts.contains { $0.source.contains("hushApplyTypography") } }
    var pageToolsVerified: Bool {
        guard pageTools.accessibilityIdentifier == "HUSHPageTools" else { return false }
        setZoom(1.25)
        let scaled = abs(page.pageZoom - 1.25) < 0.001
        setZoom(1.0)
        return scaled && abs(page.pageZoom - 1.0) < 0.001
    }
#endif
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
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        preferences.preferredContentMode = desktopMode ? .desktop : .mobile
        self.webView(webView,decidePolicyFor:action) { policy in decisionHandler(policy,preferences) }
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
        if navigationResponse.isForMainFrame, let response = navigationResponse.response as? HTTPURLResponse { mainHTTPStatus = response.statusCode }
        if navigationResponse.canShowMIMEType { decisionHandler(.allow) } else { decisionHandler(.download) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, let raw = action.request.url?.absoluteString, httpsURL(raw) != nil { webView.load(action.request) }
        return nil
    }
    func webView(_ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo, completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) { completionHandler(nil) }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loadStarted = Date(); mainHTTPStatus = nil; loadError = nil; loadPhase = "Connecting"
        status("Loading page…")
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        loadPhase = "Receiving document"
        if let url = webView.url, httpsURL(url.absoluteString) != nil { lastCommitted = url; address.text = url.absoluteString }
        update()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        update(); loadPhase = "Document loaded"
        if let code = mainHTTPStatus, code >= 400 { status("Website returned HTTP " + String(code)) }
        else { status(protectionOn ? "Tracker protection on" : "Tracker protection relaxed") }
    }
    private func pageFailed(_ error: Error) {
        let e = error as NSError
        update()
        guard !(e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled) else { return }
        loadPhase = "Failed"
        loadError = loadError ?? (e.domain + " " + String(e.code))
        status("Page could not load · " + (loadError ?? "Unknown error"))
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { pageFailed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { pageFailed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { loadPhase = "Web content process stopped"; status("Page paused. Tap Reload to restore it."); update() }
#if HUSH_SMOKE_TEST
    var diagnosticsInstalled: Bool {
        page.configuration.userContentController.userScripts.contains { $0.source == Self.diagnosticScript } &&
        statusLabel.isUserInteractionEnabled && statusLabel.accessibilityTraits.contains(.button)
    }
#endif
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
