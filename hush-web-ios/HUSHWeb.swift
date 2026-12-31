import UIKit
import WebKit

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = HushHome()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

private func httpsURL(_ raw: String) -> URL? {
    guard let parts = URLComponents(string: raw), parts.scheme?.lowercased() == "https",
          let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil else { return nil }
    return parts.url
}

final class HushHome: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private var shell: WKWebView!
    private var homeURL: URL!
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(self, name: "hushBrowse")
        config.userContentController.add(self, name: "hushBackup")
        shell = WKWebView(frame: .zero, configuration: config)
        shell.navigationDelegate = self
        shell.uiDelegate = self
        shell.scrollView.contentInsetAdjustmentBehavior = .never
        shell.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(shell)
        NSLayoutConstraint.activate([
            shell.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            shell.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            shell.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shell.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        guard let page = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") else { return }
        homeURL = page
        shell.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, url.isFileURL, url.standardizedFileURL.path == homeURL?.standardizedFileURL.path else {
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.standardizedFileURL.path == homeURL?.standardizedFileURL.path,
              presentedViewController == nil else { return }
        if message.name == "hushBackup", let backup = message.body as? String, backup.utf8.count < 5_000_000 {
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("HUSH-encrypted-session-backup.json")
            if let data = backup.data(using: .utf8), (try? data.write(to: dest, options: [.atomic, .completeFileProtection])) != nil {
                present(UIActivityViewController(activityItems: [dest], applicationActivities: nil), animated: true)
            }
            return
        }
        guard message.name == "hushBrowse", let body = message.body as? [String:Any],
              let raw = body["url"] as? String, let url = httpsURL(raw) else { return }
        let browser = HushPage(initial: url, temporary: body["temporary"] as? Bool ?? true)
        browser.finished = { [weak self] last in
            guard let last = last, let data = try? JSONSerialization.data(withJSONObject: [last.absoluteString]),
                  let argument = String(data: data, encoding: .utf8) else { return }
            self?.shell.evaluateJavaScript("window.hushNativeClosed(" + argument + "[0])", completionHandler: nil)
        }
        let nav = UINavigationController(rootViewController: browser)
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: "HUSH", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: "HUSH", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "Continue", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
}

final class HushPage: UIViewController, WKNavigationDelegate, WKUIDelegate, UITextFieldDelegate {
    let initial: URL
    let temporary: Bool
    var finished: ((URL?) -> Void)?
    private var page: WKWebView!
    private let address = UITextField()
    private var back: UIBarButtonItem!
    private var forward: UIBarButtonItem!
    private var lastCommitted: URL?
    init(initial: URL, temporary: Bool) { self.initial = initial; self.temporary = temporary; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) unsupported") }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let config = WKWebViewConfiguration()
        config.websiteDataStore = temporary ? .nonPersistent() : .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        page = WKWebView(frame: .zero, configuration: config)
        page.navigationDelegate = self; page.uiDelegate = self
        page.allowsBackForwardNavigationGestures = true
        page.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(page)
        NSLayoutConstraint.activate([page.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                                    page.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
                                    page.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                                    page.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        address.borderStyle = .roundedRect
        address.font = .systemFont(ofSize: 15)
        address.autocapitalizationType = .none
        address.autocorrectionType = .no
        address.keyboardType = .URL
        address.returnKeyType = .go
        address.clearButtonMode = .whileEditing
        address.delegate = self
        address.text = initial.absoluteString
        navigationItem.titleView = address
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "HUSH", style: .plain, target: self, action: #selector(done))
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(reload))
        back = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(goBack))
        forward = UIBarButtonItem(image: UIImage(systemName: "chevron.right"), style: .plain, target: self, action: #selector(goForward))
        let label = UIBarButtonItem(title: temporary ? "Temporary" : "HUSH Browser", style: .plain, target: nil, action: nil)
        label.isEnabled = false
        toolbarItems = [back, UIBarButtonItem.flexibleSpace(), forward, UIBarButtonItem.flexibleSpace(), label]
        navigationController?.setToolbarHidden(false, animated: false)
        go(initial)
    }
    private func go(_ url: URL) { page.load(URLRequest(url: url)); update() }
    @objc private func done() { let last = lastCommitted; let callback = finished; dismiss(animated: true) { callback?(last) } }
    @objc private func reload() { page.reload() }
    @objc private func goBack() { if page.canGoBack { page.goBack() } }
    @objc private func goForward() { if page.canGoForward { page.goForward() } }
    private func update() { back?.isEnabled = page.canGoBack; forward?.isEnabled = page.canGoForward }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let raw = (textField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = httpsURL(raw) ?? (raw.contains(" ") ? nil : httpsURL("https://" + raw)) { go(url) }
        else { var c = URLComponents(string: "https://duckduckgo.com/")!; c.queryItems = [URLQueryItem(name:"q",value:raw)]; if let url = c.url { go(url) } }
        textField.resignFirstResponder(); return true
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let raw = action.request.url?.absoluteString else { decisionHandler(.cancel); return }
        if let _ = httpsURL(raw) { decisionHandler(.allow) }
        else if action.targetFrame?.isMainFrame == false && raw == "about:blank" { decisionHandler(.allow) }
        else { decisionHandler(.cancel) }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, let raw = action.request.url?.absoluteString, httpsURL(raw) != nil { webView.load(action.request) }
        return nil
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if let url = webView.url, httpsURL(url.absoluteString) != nil { lastCommitted = url; address.text = url.absoluteString }; update()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { update() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { update() }
}
