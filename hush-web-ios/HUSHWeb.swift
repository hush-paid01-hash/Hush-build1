import UIKit
import WebKit

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var privacyCover: UIView?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = HushHome()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
    func applicationWillResignActive(_ application: UIApplication) {
        guard let window = window, privacyCover == nil else { return }
        let cover = UIView(frame: window.bounds)
        cover.backgroundColor = .systemBackground
        let title = UILabel(frame: cover.bounds)
        title.text = "HUSH"; title.textAlignment = .center; title.font = .boldSystemFont(ofSize: 32)
        cover.addSubview(title); window.addSubview(cover); privacyCover = cover
    }
    func applicationDidBecomeActive(_ application: UIApplication) { privacyCover?.removeFromSuperview(); privacyCover = nil }

}

func httpsURL(_ raw: String) -> URL? {
    guard let parts = URLComponents(string: raw), parts.scheme?.lowercased() == "https",
          let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil else { return nil }
    return parts.url
}

final class HushHome: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private var shell: WKWebView!
    private let vpnButton = UIButton(type: .system)
    private let proxyButton = UIButton(type: .system)
    private var homeURL: URL!
    private var temporaryStores: [String: WKWebsiteDataStore] = [:]
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(self, name: "hushBrowse")
        config.userContentController.add(self, name: "hushBackup")
        config.userContentController.add(self, name: "hushSession")
        config.userContentController.add(self, name: "hushSettings")
        shell = WKWebView(frame: .zero, configuration: config)
        shell.navigationDelegate = self
        shell.uiDelegate = self
        shell.scrollView.contentInsetAdjustmentBehavior = .never
        shell.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(shell)
        var vpnConfig = UIButton.Configuration.tinted()
        vpnConfig.title = "VPN"
        vpnConfig.image = UIImage(systemName: "lock.shield")
        vpnConfig.imagePadding = 6
        vpnButton.configuration = vpnConfig
        vpnButton.accessibilityIdentifier = "HUSHVPNButton"
        vpnButton.addTarget(self, action: #selector(openVPN), for: .touchUpInside)
        vpnButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(vpnButton)
        var proxyConfig = UIButton.Configuration.tinted()
        proxyConfig.title = "Proxy"
        proxyConfig.image = UIImage(systemName: "network")
        proxyConfig.imagePadding = 6
        proxyButton.configuration = proxyConfig
        proxyButton.accessibilityIdentifier = "HUSHProxyButton"
        proxyButton.addTarget(self, action: #selector(openProxy), for: .touchUpInside)
        proxyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(proxyButton)
        NSLayoutConstraint.activate([
            proxyButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            proxyButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            proxyButton.heightAnchor.constraint(equalToConstant: 44),
            vpnButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            vpnButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            vpnButton.heightAnchor.constraint(equalToConstant: 44),
            shell.topAnchor.constraint(equalTo: vpnButton.bottomAnchor),
            shell.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            shell.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shell.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        guard let page = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") else { return }
        homeURL = page
        shell.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }
    @objc private func openVPN() { HushVPN.show(from: self) }
    @objc private func openProxy() { present(UINavigationController(rootViewController: HushProxyPanel()), animated: true) }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, url.isFileURL, url.standardizedFileURL.path == homeURL?.standardizedFileURL.path else {
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.standardizedFileURL.path == homeURL?.standardizedFileURL.path,
              presentedViewController == nil else { return }
        if message.name == "hushSettings", let target = message.body as? String {
            if target == "vpn" { openVPN() }
            else if target == "proxy" { openProxy() }
            return
        }
        if message.name == "hushSession", let body = message.body as? [String: String] {
            if body["action"] == "clear" { temporaryStores.removeAll() }
            else if body["action"] == "close", let id = body["id"] { temporaryStores.removeValue(forKey: id) }
            return
        }
        if message.name == "hushBackup", let backup = message.body as? String, backup.utf8.count < 5_000_000 {
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("HUSH-encrypted-session-backup.json")
            if let data = backup.data(using: .utf8), (try? data.write(to: dest, options: [.atomic, .completeFileProtection])) != nil {
                present(UIActivityViewController(activityItems: [dest], applicationActivities: nil), animated: true)
            }
            return
        }
        guard message.name == "hushBrowse", let body = message.body as? [String:Any],
              let raw = body["url"] as? String, let url = httpsURL(raw) else { return }
        let temporary = body["temporary"] as? Bool ?? true
        let id = body["id"] as? String ?? UUID().uuidString
        let store: WKWebsiteDataStore
        if temporary {
            if temporaryStores.count >= 32 && temporaryStores[id] == nil { temporaryStores.removeAll() }
            store = temporaryStores[id] ?? .nonPersistent()
            temporaryStores[id] = store
        } else { store = .default() }
        do { try HushProxyStore.apply(to: store) } catch {
            let a = UIAlertController(title:"Proxy unavailable",message:"HUSH will not open a direct connection while proxy mode is enabled. Return to Proxy Settings to repair or explicitly disable it.",preferredStyle:.alert)
            a.addAction(UIAlertAction(title:"OK",style:.default)); present(a,animated:true); return
        }
        let browser = HushPage(initial: url, temporary: temporary, store: store)
        browser.typography = HushTypography(size:body["textSize"] as? Int ?? 100,font:body["font"] as? String ?? "original")
        browser.typographyChanged = { [weak self] value in
            guard !temporary else { return }
            self?.shell.evaluateJavaScript("window.hushNativeTypography(" + String(value.size) + ",'" + value.font + "')",completionHandler:nil)
        }
        browser.finished = { [weak self] last,panel in
            guard let data = try? JSONSerialization.data(withJSONObject:[last?.absoluteString ?? "",panel ?? ""]),
                  let argument = String(data:data,encoding:.utf8) else { return }
            self?.shell.evaluateJavaScript("(function(a){if(a[0])window.hushNativeClosed(a[0]);if(a[1])window.hushOpenPanel(a[1]);})(" + argument + ")",completionHandler:nil)
        }
        browser.bookmarkPage = { [weak self] url, completed in
            guard let self = self, !temporary, let raw = try? JSONSerialization.data(withJSONObject:[url.absoluteString]),
                  let arg = String(data:raw,encoding:.utf8) else { completed("Bookmark unavailable"); return }
            self.shell.evaluateJavaScript("window.hushNativeBookmark(" + arg + "[0])") { value,error in
                completed(error == nil ? (value as? String ?? "Bookmark unavailable") : "Bookmark unavailable")
            }
        }
        browser.modalPresentationStyle = .fullScreen
        present(browser, animated: true)
    }
#if HUSH_SMOKE_TEST
    private func capturePanels(_ names:[String],directory:URL,completion:@escaping () -> Void) {
        guard let name = names.first else {
            shell.evaluateJavaScript("document.getElementById('settingsPanel').querySelector('[data-close-screen]').click()") { _,_ in completion() }
            return
        }
        shell.evaluateJavaScript("window.hushOpenPanel('" + name + "')") { [weak self] _,_ in
            guard let self = self else { completion(); return }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45) {
                self.shell.takeSnapshot(with:nil) { image,_ in
                    if let image = image { try? image.pngData()?.write(to:directory.appendingPathComponent("hush-" + name + ".png")) }
                    self.capturePanels(Array(names.dropFirst()),directory:directory,completion:completion)
                }
            }
        }
    }
    private var hasSmokeRun = false
    private var proxyProbe: WKWebView?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !hasSmokeRun else { return }; hasSmokeRun = true
        let script = """
        try {
        const wait = async fn => {for(let i=0;i<150;i++){if(fn())return;await new Promise(r=>setTimeout(r,100))}throw Error('UI timeout')};
        if(!window.isSecureContext || !crypto.subtle) throw Error('No WebCrypto secure context');
        localStorage.setItem('hush-smoke-check','ok');
        if(localStorage.getItem('hush-smoke-check')!=='ok')throw Error('No storage');
        localStorage.removeItem('hush-smoke-check');
        const by=id=>document.getElementById(id);
        const testPass='HushSmokeTestOnly-2026';
        const blank={history:[''],index:0,private:false};
        const oldState={tabs:[blank,{history:['','https://restored-tab.example/'],index:1,private:false}],active:0,bookmarks:['https://restored-bookmark.example/'],recent:['https://restored-history.example/'],favorites:[{title:'Restored favorite',url:'https://restored-favorite.example/'}],closed:[],theme:'light',engine:'duckduckgo',saveHistory:true,allowExternal:false};
        const enc=new TextEncoder(),dec=new TextDecoder();
        const aad=enc.encode('HUSH browser local session v1');
        const b64=b=>btoa(String.fromCharCode(...new Uint8Array(b)));
        const from64=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0));
        const getKey=async(pass,salt)=>{
          const k=await crypto.subtle.importKey('raw',enc.encode(pass),'PBKDF2',false,['deriveKey']);
          return crypto.subtle.deriveKey({name:'PBKDF2',salt,iterations:600000,hash:'SHA-256'},k,{name:'AES-GCM',length:256},false,['encrypt','decrypt']);
        };
        const makeBackup=async state=>{
          const salt=crypto.getRandomValues(new Uint8Array(16)),iv=crypto.getRandomValues(new Uint8Array(12)),key=await getKey(testPass,salt);
          const cipher=await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:aad,tagLength:128},key,enc.encode(JSON.stringify(state)));
          return JSON.stringify({v:1,kdf:'PBKDF2-SHA256',iterations:600000,salt:b64(salt),iv:b64(iv),cipher:b64(cipher)});
        };
        const readSaved=async()=>{
          const v=JSON.parse(localStorage.getItem('hush-encrypted-session-v1')),k=await getKey(testPass,from64(v.salt));
          return JSON.parse(dec.decode(await crypto.subtle.decrypt({name:'AES-GCM',iv:from64(v.iv),additionalData:aad,tagLength:128},k,from64(v.cipher))));
        };
        const setBackup=raw=>{
          const dt=new DataTransfer();dt.items.add(new File([raw],'HUSH-encrypted-session-backup.json',{type:'application/json'}));
          by('restoreFile').files=dt.files;by('restoreFile').dispatchEvent(new Event('change'));
        };
        by('restoreFirst').click();
        const fixture=await makeBackup(oldState);
        setBackup(fixture);by('restorePassword').value='incorrect';by('restoreForm').requestSubmit();
        await wait(()=>by('restoreError').textContent.length>0);
        if(localStorage.getItem('hush-encrypted-session-v1')!==null||!by('restoreCommit').hidden)throw Error('Wrong backup passphrase mutated data');
        by('restorePassword').value=testPass;by('restoreForm').requestSubmit();await wait(()=>!by('restoreCommit').hidden);
        if(!by('restorePreview').textContent.includes('1 bookmarks')||localStorage.getItem('hush-encrypted-session-v1')!==null)throw Error('Backup preview mutated data');
        by('restoreCommit').click();await wait(()=>!by('main').hidden);
        const restored=await readSaved();
        if(restored.bookmarks[0]!==oldState.bookmarks[0]||restored.favorites[0].title!=='Restored favorite'||restored.tabs.length!==2||restored.recent[0]!==oldState.recent[0])throw Error('Fresh backup restore failed');
        const raw=localStorage.getItem('hush-encrypted-session-v1');
        const vault=JSON.parse(raw);
        if(vault.kdf!=='PBKDF2-SHA256'||!vault.cipher||raw.includes('HushSmokeTestOnly'))throw Error('Invalid ciphertext');
        const quick=document.getElementById('quickActions').querySelectorAll('button').length;
        if(quick!==4)throw Error('Missing quick actions');
        const result=window.hushNativeBookmark('https://example.com/');
        if(result!=='Bookmark added')throw Error('Native bookmark bridge failed');
        const opened=name=>by(name+'Panel').open;
        by('openBookmarks').click();
        if(!opened('bookmarks')||opened('history')||opened('settings')||!by('bookmarksContent').textContent.includes('example.com'))throw Error('Bookmarks screen not independent');
        by('bookmarkSort').value='alphabetical';by('bookmarkSort').dispatchEvent(new Event('change'));
        const ordered=Array.from(by('bookmarksContent').querySelectorAll('.collectionText strong')).map(e=>e.textContent);
        if(ordered[0]!=='example.com'||ordered[1]!=='restored-bookmark.example')throw Error('Bookmark sort failed');
        by('bookmarksSearch').value='no-match';by('bookmarksSearch').dispatchEvent(new Event('input'));
        if(!by('bookmarksContent').textContent.includes('No matches'))throw Error('Bookmark search failed');
        by('bookmarksPanel').querySelector('[data-close-screen]').click();
        by('openHistory').click();
        if(!opened('history')||opened('bookmarks')||opened('settings')||!by('historyContent').textContent.includes('restored-history.example')||by('historyContent').textContent.includes('example.com'))throw Error('History screen not independent');
        by('historyPanel').querySelector('[data-close-screen]').click();
        by('openSettings').click();
        if(!opened('settings')||opened('bookmarks')||opened('history')||!by('settingsContent').textContent.includes('Connections')||!by('settingsContent').textContent.includes('Search engine'))throw Error('Settings screen not independent');
        if(!by('settingsContent').textContent.includes('2 bookmarks'))throw Error('Missing browsing-data summary');
        const choose=(id,value)=>{by(id).value=value;by(id).dispatchEvent(new Event('change'))};
        choose('uiTextSize','130');choose('uiFont','serif');choose('webTextSize','150');choose('webFont','mono');
        const pref=JSON.parse(localStorage.getItem('hush-appearance-v1'));
        const sample=document.querySelector('.typePreview'),sampleStyle=getComputedStyle(sample);
        if(pref.uiSize!==130||pref.uiFont!=='serif'||pref.webSize!==150||pref.webFont!=='mono'||!sampleStyle.fontFamily.includes('Georgia')||parseFloat(sampleStyle.fontSize)<21)throw Error('Appearance settings failed');
        choose('uiTextSize','100');choose('uiFont','system');
        const fixtureText=document.createElement('p'),fixtureCode=document.createElement('code');
        fixtureText.textContent='Readable fixture';fixtureCode.textContent='Code fixture';
        fixtureText.style.fontSize='20px';fixtureCode.style.fontSize='20px';document.body.append(fixtureText,fixtureCode);
        hushApplyTypography(150,'serif');
        if(Math.abs(parseFloat(getComputedStyle(fixtureText).fontSize)-30)>0.01||!getComputedStyle(fixtureText).fontFamily.includes('Georgia')||getComputedStyle(fixtureCode).fontSize!=='20px')throw Error('Website typography failed');
        hushApplyTypography(100,'original');
        if(getComputedStyle(fixtureText).fontSize!=='20px'||fixtureText.style.getPropertyValue('font-family')!=='')throw Error('Typography reset failed');
        fixtureText.remove();fixtureCode.remove();
        const restoreButton=Array.from(by('settingsContent').querySelectorAll('button')).find(b=>b.textContent.includes('Restore encrypted backup'));
        restoreButton.click();await wait(()=>by('restoreDialog').open);
        const more={...oldState,bookmarks:['https://second-bookmark.example/','https://restored-bookmark.example/']};
        const next=await makeBackup(more);setBackup(next);by('restorePassword').value=testPass;by('restoreForm').requestSubmit();await wait(()=>!by('restoreCommit').hidden);
        const before=localStorage.getItem('hush-encrypted-session-v1');
        by('restoreCancel').click();await wait(()=>!by('restoreDialog').open);
        if(before!==localStorage.getItem('hush-encrypted-session-v1'))throw Error('Cancelled restore changed storage');
        by('openSettings').click();Array.from(by('settingsContent').querySelectorAll('button')).find(b=>b.textContent.includes('Restore encrypted backup')).click();
        setBackup(next);by('restorePassword').value=testPass;by('restoreForm').requestSubmit();await wait(()=>!by('restoreCommit').hidden);
        by('restoreCommit').click();await wait(()=>!by('restoreDialog').open);
        const merged=await readSaved();
        if(merged.bookmarks.length!==3||!merged.bookmarks.includes('https://example.com/')||!merged.bookmarks.includes('https://second-bookmark.example/'))throw Error('Existing bookmarks lost');
        by('tabOverview').click();Array.from(by('sheetContent').querySelectorAll('button')).find(b=>b.textContent.includes('Duplicate current tab')).click();
        if(by('tabCount').textContent!=='3')throw Error('Duplicate tab failed');
        if(document.querySelector('.screenPanel[open]'))throw Error('Panel failed to close');
        const social=document.getElementById('social').childElementCount;
        if(social!==16)throw Error('Incorrect directory');
        return JSON.stringify({ok:true,secureContext:true,encryptedSession:true,socialIcons:social,quickActions:quick,nativeBookmarkBridge:true,separateScreensVerified:true,backupRestoreVerified:true,backupMergeVerified:true,wrongPassphraseRejected:true,cancelledRestorePreservedData:true,bookmarkSortVerified:true,duplicateTabVerified:true,appearanceControlsVerified:true,websiteTypographyVerified:true,typographyResetVerified:true,version:document.querySelector('.brand small').textContent});
        } catch(e) {return JSON.stringify({ok:false,error:String(e),stack:String(e?.stack||'')});}
        """
        shell.callAsyncJavaScript((HushTypography.source ?? "") + "\n" + script, arguments: [:], in: nil, in: .page) { [weak self] result in
            guard let self = self else { return }
            let dir = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
            func report(_ data: [String: Any]) {
                if let bytes = try? JSONSerialization.data(withJSONObject: data) { try? bytes.write(to: dir.appendingPathComponent("hush-smoke.json")) }
            }
            switch result {
            case .failure(let error): report(["ok":false,"error":error.localizedDescription])
            case .success(let value):
                guard let raw = value as? String, let bytes = raw.data(using: .utf8),
                      var results = (try? JSONSerialization.jsonObject(with: bytes)) as? [String:Any] else {
                    report(["ok":false,"error":"Bad JavaScript smoke result"]); return
                }
                guard results["ok"] as? Bool == true else { report(results); return }
                let shot = UIGraphicsImageRenderer(size: self.view.bounds.size).image { _ in
                    self.view.drawHierarchy(in: self.view.bounds, afterScreenUpdates: true)
                }
                try? shot.pngData()?.write(to: dir.appendingPathComponent("hush-start.png"))
                do {
                    let ordinary = URL(string:"https://example.com/?q=hi&utm_source=test")!
                    let signed = URL(string:"https://example.com/?token=abc&utm_source=test")!
                    guard HushPolicy.clean(ordinary).absoluteString == "https://example.com/?q=hi",
                          HushPolicy.clean(signed) == signed,
                          HushPolicy.isTracker(URL(string:"https://www.google-analytics.com/collect")!),
                          !HushPolicy.isTracker(URL(string:"https://www.instagram.com/")!),
                          let rules = HushPolicy.rules() else { report(["ok":false,"error":"Tracker policy failure"]); return }
                    let store = HushDownloadStore(temporary:true)
                    defer { store.clearTemporary() }
                    let file = try store.destination("../../test.txt")
                    try Data("download test".utf8).write(to:file)
                    guard store.files().isEmpty else { report(["ok":false,"error":"Partial download visible"]); return }
                    try store.complete(file)
                    guard store.files().count == 1, store.files().first?.lastPathComponent == "test.txt" else { report(["ok":false,"error":"Download completion failed"]); return }
                    results["downloadStorage"] = true; results["trackerPolicy"] = true
                    let vpnPreview = HushVPN(); vpnPreview.loadViewIfNeeded()
                    guard self.vpnButton.configuration?.title == "VPN", vpnPreview.title == "HUSH VPN" else { report(["ok":false,"error":"VPN controls not present"]); return }
                    results["vpnControlsRendered"] = true
                    results["vpnTunnelTested"] = false
                    let proxyPanel = HushProxyPanel(); proxyPanel.loadViewIfNeeded()
                    guard self.proxyButton.configuration?.title == "Proxy", proxyPanel.title == "Proxy Settings" else { report(["ok":false,"error":"Proxy UI missing"]); return }
                    results["proxyControlsRendered"] = true
                    if #available(iOS 17.0,*) {
                        let fixture = HushProxySettings(method:.http,host:"127.0.0.1",port:18765,username:"",password:"")
                        let proxy = try HushProxyStore.configuration(fixture)
                        guard !proxy.allowFailover else { report(["ok":false,"error":"Proxy allows direct fallback"]); return }
                        let socks = try HushProxyStore.configuration(HushProxySettings(method:.socks,host:"127.0.0.1",port:18765,username:"test",password:"test"))
                        guard !socks.allowFailover else { report(["ok":false,"error":"SOCKS allows direct fallback"]); return }
                        let store = WKWebsiteDataStore.nonPersistent()
                        store.proxyConfigurations = [proxy]
                        let settings = WKWebViewConfiguration(); settings.websiteDataStore = store
                        let probe = WKWebView(frame:.zero,configuration:settings)
                        self.proxyProbe = probe
                        probe.load(URLRequest(url:URL(string:"https://hush-proxy-test.invalid/")!))
                        results["proxyConfiguration"] = store.proxyConfigurations.count == 1
                        results["proxyFailoverBlocked"] = true
                    }
                    WKContentRuleListStore.default().compileContentRuleList(forIdentifier:"HUSH-smoke-rules-v08",encodedContentRuleList:rules) { rule, error in
                        DispatchQueue.main.async {
                            guard rule != nil else { report(["ok":false,"error":error?.localizedDescription ?? "Rule compile failed"]); return }
                            results["contentRulesCompiled"] = true
                            self.capturePanels(["bookmarks","history","settings"],directory:dir) {
                            self.shell.evaluateJavaScript("document.querySelector('[aria-label=\"Social: Instagram\"]').click()") { _, error in
                                guard error == nil else { report(["ok":false,"error":"Could not select Instagram"]); return }
                                DispatchQueue.main.asyncAfter(deadline:.now()+2) {
                                    guard let browser = self.presentedViewController as? HushPage, browser.initial.host == "www.instagram.com" else {
                                        report(["ok":false,"error":"In-app native browser bridge did not open"]); return
                                    }
                                    results["inAppInstagramView"] = true
                                    guard browser.diagnosticsInstalled else { report(["ok":false,"error":"Page diagnostics missing"]); return }
                                    results["pageDiagnosticsInstalled"] = true
                                    guard browser.pageToolsVerified else { report(["ok":false,"error":"Page tools or zoom failed"]); return }
                                    results["pageToolsVerified"] = true
                                    guard browser.typographyInstalled, browser.typography.size == 150, browser.typography.font == "mono" else { report(["ok":false,"error":"Typography bridge failed"]); return }
                                    results["typographyBridgeVerified"] = true
                                    report(results)
                                }
                            }
                            }
                        }
                    }
                } catch { report(["ok":false,"error":error.localizedDescription]) }
            }
        }

    }
#endif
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
