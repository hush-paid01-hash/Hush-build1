import UIKit
import WebKit
import Network
import Security

struct HushProxySettings: Codable {
    enum Method: String,Codable,CaseIterable {
        case http = "HTTP CONNECT", https = "HTTPS CONNECT", socks = "SOCKS5"
    }
    let method:Method
    let host:String
    let port:UInt16
    let username:String
    let password:String
    var valid:Bool {
        !host.isEmpty && host.utf8.count <= 253 && host.range(of:"^[A-Za-z0-9.-]+$",options:.regularExpression) != nil && port > 0 && ((username.isEmpty && password.isEmpty) || (!username.isEmpty && !password.isEmpty))
    }
}

@MainActor enum HushProxyStore {
    private static let service = "HUSH.Browser.Proxy"
    private static let flag = "hush.proxy.enabled.v1"
    private static var query:[String:Any] { [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"active"] }
    enum Failure: Error { case unsupported, invalid, missing, storage(OSStatus) }
    static var enabled:Bool { UserDefaults.standard.bool(forKey:flag) }

    static func read() throws -> HushProxySettings {
        var q = query; q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var found:CFTypeRef?
        let result = SecItemCopyMatching(q as CFDictionary,&found)
        guard result == errSecSuccess else { throw Failure.storage(result) }
        guard let data = found as? Data, let s = try? JSONDecoder().decode(HushProxySettings.self,from:data), s.valid else { throw Failure.invalid }
        return s
    }

    static func save(_ s:HushProxySettings) throws {
        guard #available(iOS 17.0,*),s.valid else { throw Failure.invalid }
        let data = try JSONEncoder().encode(s)
        let value:[String:Any] = [kSecValueData as String:data,kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let update = SecItemUpdate(query as CFDictionary,value as CFDictionary)
        if update == errSecItemNotFound {
            let add = query.merging(value) { _,new in new }
            let result = SecItemAdd(add as CFDictionary,nil)
            guard result == errSecSuccess else { throw Failure.storage(result) }
        } else if update != errSecSuccess { throw Failure.storage(update) }
        UserDefaults.standard.set(true,forKey:flag)
    }

    static func disable() { UserDefaults.standard.set(false,forKey:flag) }
    static func forget() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw Failure.storage(result) }
        disable()
    }

    @available(iOS 17.0,*)
    static func configuration(_ s:HushProxySettings) throws -> ProxyConfiguration {
        guard s.valid,let port = NWEndpoint.Port(rawValue:s.port) else { throw Failure.invalid }
        let end = NWEndpoint.hostPort(host:NWEndpoint.Host(s.host),port:port)
        var proxy:ProxyConfiguration
        switch s.method {
        case .http: proxy = ProxyConfiguration(httpCONNECTProxy:end,tlsOptions:nil)
        case .https: proxy = ProxyConfiguration(httpCONNECTProxy:end,tlsOptions:NWProtocolTLS.Options())
        case .socks: proxy = ProxyConfiguration(socksv5Proxy:end)
        }
        if !s.username.isEmpty { proxy.applyCredential(username:s.username,password:s.password) }
        proxy.allowFailover = false
        return proxy
    }
    static func apply(to store:WKWebsiteDataStore) throws {
        if #available(iOS 17.0,*) {
            if enabled {
                let config = try configuration(read())
                store.proxyConfigurations = [config]
            } else {
                store.proxyConfigurations = []
            }
        } else if enabled { throw Failure.unsupported }
    }
}

final class HushProxyPanel:UIViewController {
    private let state = UILabel()
    private let method = UISegmentedControl(items:HushProxySettings.Method.allCases.map(\.rawValue))
    private let host = UITextField()
    private let port = UITextField()
    private let user = UITextField()
    private let password = UITextField()
    private let enableButton = UIButton(type:.system)
    var changed:(()->Void)?
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Proxy Settings"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem:.done,target:self,action:#selector(close))
        state.textAlignment = .center
        state.font = .preferredFont(forTextStyle:.title2)
        state.numberOfLines = 0
        method.selectedSegmentIndex = 0
        for (field,placeholder) in [(host,"Proxy hostname"),(port,"Port"),(user,"Proxy username"),(password,"Proxy password")] {
            field.placeholder = placeholder; field.borderStyle = .roundedRect
            field.autocapitalizationType = .none; field.autocorrectionType = .no
            field.heightAnchor.constraint(greaterThanOrEqualToConstant:46).isActive = true
        }
        host.keyboardType = .URL; port.keyboardType = .numberPad; password.isSecureTextEntry = true
        password.textContentType = .password
        let disableButton = UIButton(type:.system), forgetButton = UIButton(type:.system)
        for (b,t,a) in [(enableButton,"Save and enable proxy",#selector(enable)),(disableButton,"Disable proxy",#selector(disable)),(forgetButton,"Forget proxy credentials",#selector(forget))] {
            var c = UIButton.Configuration.tinted()
            c.title = t
            c.baseForegroundColor = b === forgetButton ? .systemRed : .systemBlue
            b.configuration = c; b.heightAnchor.constraint(greaterThanOrEqualToConstant:48).isActive = true
            b.addTarget(self,action:a,for:.touchUpInside)
        }
        let info = UILabel()
        info.text = "For 711Proxy, copy the host, port and generated sub-user credentials from Proxy Setup. Choose HTTP CONNECT or SOCKS5 according to your provider. HTTPS CONNECT encrypts the connection to a TLS-capable proxy; HTTP and SOCKS5 credentials may travel unencrypted. A proxy is not a device VPN. HUSH blocks automatic direct fallback when proxy mode is enabled. Verify your outgoing IP before sensitive browsing."
        info.font = .preferredFont(forTextStyle:.footnote); info.textColor = .secondaryLabel; info.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews:[state,method,host,port,user,password,enableButton,disableButton,forgetButton,info]); stack.axis = .vertical; stack.spacing = 14
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll); scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor),scroll.bottomAnchor.constraint(equalTo:view.keyboardLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo:view.leadingAnchor),scroll.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            stack.topAnchor.constraint(equalTo:scroll.contentLayoutGuide.topAnchor,constant:24),stack.bottomAnchor.constraint(equalTo:scroll.contentLayoutGuide.bottomAnchor,constant:-24),
            stack.leadingAnchor.constraint(equalTo:scroll.contentLayoutGuide.leadingAnchor,constant:20),stack.trailingAnchor.constraint(equalTo:scroll.contentLayoutGuide.trailingAnchor,constant:-20),
            stack.widthAnchor.constraint(equalTo:scroll.frameLayoutGuide.widthAnchor,constant:-40)
        ])
        if let s = try? HushProxyStore.read() {
            method.selectedSegmentIndex = HushProxySettings.Method.allCases.firstIndex(of:s.method) ?? 0
            host.text = s.host; port.text = String(s.port); user.text = s.username
            // Never put a stored password back into a visible editable field.
            password.placeholder = "Enter password to change settings"
        }
        refresh()
        if #unavailable(iOS 17.0) { method.isEnabled = false; enableButton.isEnabled = false; state.text = "Proxy needs iOS 17 or later" }
    }
    private func refresh() { state.text = HushProxyStore.enabled ? "Proxy configured · not verified" : "Proxy disabled" }
    private func alert(_ title:String,_ msg:String) { let a = UIAlertController(title:title,message:msg,preferredStyle:.alert); a.addAction(UIAlertAction(title:"OK",style:.default)); present(a,animated:true) }
    @objc private func close() { dismiss(animated:true) }
    @objc private func enable() {
        guard method.selectedSegmentIndex >= 0,method.selectedSegmentIndex < HushProxySettings.Method.allCases.count,
              let portNumber = UInt16((port.text ?? "").trimmingCharacters(in:.whitespacesAndNewlines)) else { alert("Invalid proxy","Enter a port from 1 to 65535."); return }
        let s = HushProxySettings(method:HushProxySettings.Method.allCases[method.selectedSegmentIndex],host:(host.text ?? "").trimmingCharacters(in:.whitespacesAndNewlines),port:portNumber,username:user.text ?? "",password:password.text ?? "")
        guard s.valid else { alert("Invalid proxy","Enter the hostname, valid port, and both username and password (or neither for a whitelisted proxy)."); return }
        do {
            try HushProxyStore.save(s); password.text = nil; password.placeholder = "Enter password to change settings"
            refresh(); changed?()
            alert("Proxy enabled","HUSH will use this proxy when opening websites. Confirm its outgoing IP with a trusted IP-check website. If the proxy cannot connect, websites should fail rather than switch to a direct route.")
        } catch { alert("Proxy not saved","Unable to save the configuration securely. No new proxy has been enabled.") }
    }
    @objc private func disable() { HushProxyStore.disable(); refresh(); changed?() }
    @objc private func forget() {
        let a = UIAlertController(title:"Forget proxy?",message:"This removes the stored proxy address and login from HUSH and disables proxy mode.",preferredStyle:.alert)
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.addAction(UIAlertAction(title:"Forget",style:.destructive) { [weak self] _ in
            guard let self = self else { return }
            do { try HushProxyStore.forget(); self.host.text = nil; self.port.text = nil; self.user.text = nil; self.password.text = nil; self.password.placeholder = "Proxy password"; self.refresh(); self.changed?() }
            catch { self.alert("Unable to forget","Keychain could not remove the stored credentials.") }
        })
        present(a,animated:true)
    }
}
