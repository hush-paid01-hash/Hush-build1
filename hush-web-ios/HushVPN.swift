import UIKit
import NetworkExtension
import Security

final class HushVPN: UIViewController {
    private let status = UILabel()
    private let details = UILabel()
    private let configure = UIButton(type: .system)
    private let connect = UIButton(type: .system)
    private let disconnect = UIButton(type: .system)
    private let remove = UIButton(type: .system)
    private var ready = false
    private var busy = false
    private var notification: NSObjectProtocol?
    private var manager: NEVPNManager { NEVPNManager.shared() }
    private let service = "HUSH.VPN.IKEv2"
    static func show(from controller: UIViewController) {
        controller.present(UINavigationController(rootViewController: HushVPN()), animated: true)
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "HUSH VPN"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        let icon = UIImageView(image: UIImage(systemName: "lock.shield.fill"))
        icon.tintColor = .systemBlue
        icon.contentMode = .scaleAspectFit
        icon.heightAnchor.constraint(equalToConstant: 68).isActive = true
        status.font = .preferredFont(forTextStyle: .title2)
        status.textAlignment = .center
        status.numberOfLines = 0
        status.accessibilityIdentifier = "VPNStatus"
        details.font = .preferredFont(forTextStyle: .body)
        details.textColor = .secondaryLabel
        details.numberOfLines = 0
        details.textAlignment = .center
        for (button, label, selector) in [(configure,"Configure IKEv2",#selector(setup)), (connect,"Connect",#selector(start)), (disconnect,"Disconnect",#selector(stop)), (remove,"Remove HUSH VPN",#selector(deleteConfig))] {
            var config = UIButton.Configuration.filled()
            config.title = label
            config.baseBackgroundColor = button === remove ? .systemRed : .systemBlue
            button.configuration = config
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
            button.addTarget(self, action: selector, for: .touchUpInside)
        }
        configure.accessibilityIdentifier = "VPNConfigure"
        connect.accessibilityIdentifier = "VPNConnect"
        disconnect.accessibilityIdentifier = "VPNDisconnect"
        let note = UILabel()
        note.text = "HUSH uses Apple's IKEv2 system VPN. Enter your provider's server, remote ID and VPN credentials. Connecting can route other iPhone apps too. HUSH does not supply a VPN server. Your password is stored in the iPhone Keychain."
        note.font = .preferredFont(forTextStyle: .footnote)
        note.textColor = .secondaryLabel
        note.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews:[icon,status,details,configure,connect,disconnect,remove,note])
        stack.axis = .vertical
        stack.spacing = 15
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo:view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            stack.leadingAnchor.constraint(equalTo:scroll.contentLayoutGuide.leadingAnchor,constant:24),
            stack.trailingAnchor.constraint(equalTo:scroll.contentLayoutGuide.trailingAnchor,constant:-24),
            stack.topAnchor.constraint(equalTo:scroll.contentLayoutGuide.topAnchor,constant:24),
            stack.bottomAnchor.constraint(equalTo:scroll.contentLayoutGuide.bottomAnchor,constant:-24),
            stack.widthAnchor.constraint(equalTo:scroll.frameLayoutGuide.widthAnchor,constant:-48)
        ])
        #if targetEnvironment(simulator)
        status.text = "VPN requires a real iPhone"
        details.text = "The simulator can preview these controls, not establish the VPN."
        configure.isEnabled = false; connect.isEnabled = false; disconnect.isEnabled = false; remove.isEnabled = false
        #else
        status.text = "Checking VPN permission…"
        refresh()
        notification = NotificationCenter.default.addObserver(forName:.NEVPNStatusDidChange,object:nil,queue:.main) { [weak self] _ in
            self?.render()
        }
        #endif
    }
    deinit { if let notification = notification { NotificationCenter.default.removeObserver(notification) } }
    @objc private func close() { dismiss(animated:true) }
    private func refresh() {
        busy = true; render()
        manager.loadFromPreferences { [weak self] error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false; self.ready = error == nil
                self.render()
                if let error = error { self.failure(error) }
            }
        }
    }
    private var configured: Bool { manager.localizedDescription == "HUSH VPN" && manager.protocolConfiguration is NEVPNProtocolIKEv2 }
    private var otherConfiguration: Bool { manager.protocolConfiguration != nil && !configured }
    private func render() {
        navigationItem.rightBarButtonItem?.isEnabled = !busy
        let s = manager.connection.status
        let idle = s == .disconnected || s == .invalid
        configure.isEnabled = ready && !busy && idle && !otherConfiguration
        connect.isEnabled = ready && !busy && configured && manager.isEnabled && idle
        disconnect.isEnabled = ready && !busy && configured && !idle
        remove.isEnabled = ready && !busy && configured && idle
        if busy { status.text = "Working…"; details.text = nil; return }
        if !ready { status.text = "VPN unavailable"; details.text = "Check signed VPN entitlement and your iPhone's permission."; return }
        if otherConfiguration { status.text = "Another VPN configuration exists"; details.text = "HUSH will not replace it."; return }
        if !configured { status.text = "Not configured"; details.text = "Add your IKEv2 VPN provider to get started."; return }
        let statuses: [NEVPNStatus:String] = [.invalid:"Unavailable",.disconnected:"Disconnected",.connecting:"Connecting…",.connected:"Connected",.reasserting:"Reconnecting…",.disconnecting:"Disconnecting…"]
        status.text = statuses[s] ?? "Unknown status"
        details.text = manager.protocolConfiguration?.serverAddress
        status.textColor = s == .connected ? .systemGreen : .label
    }
    private func failure(_ error: Error) {
        let ns = error as NSError
        let a = UIAlertController(title:"HUSH VPN",message:"VPN operation failed (\(ns.domain) \(ns.code)). Make sure the IPA was signed with Personal VPN permission and your VPN details are valid.",preferredStyle:.alert)
        a.addAction(UIAlertAction(title:"OK",style:.default))
        if presentedViewController == nil, viewIfLoaded?.window != nil { present(a,animated:true) }
    }
    private func notice(_ text:String) {
        let a = UIAlertController(title:"HUSH VPN",message:text,preferredStyle:.alert)
        a.addAction(UIAlertAction(title:"OK",style:.default))
        present(a,animated:true)
    }
    @objc private func setup() {
        guard ready, !busy, !otherConfiguration else { return }
        let a = UIAlertController(title:"Configure IKEv2",message:"Use your VPN provider's IKEv2 username and password. The remote ID must match its certificate.",preferredStyle:.alert)
        let existing = configured ? manager.protocolConfiguration as? NEVPNProtocolIKEv2 : nil
        a.addTextField { $0.placeholder = "Server hostname"; $0.text = existing?.serverAddress; $0.autocorrectionType = .no; $0.autocapitalizationType = .none; $0.keyboardType = .URL }
        a.addTextField { $0.placeholder = "Remote ID"; $0.text = existing?.remoteIdentifier; $0.autocorrectionType = .no; $0.autocapitalizationType = .none }
        a.addTextField { $0.placeholder = "VPN username"; $0.text = existing?.username; $0.autocorrectionType = .no; $0.autocapitalizationType = .none }
        a.addTextField { $0.placeholder = "VPN password"; $0.isSecureTextEntry = true; $0.autocorrectionType = .no; $0.autocapitalizationType = .none }
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.addAction(UIAlertAction(title:"Save",style:.default) { [weak self, weak a] _ in
            guard let self = self, let fields = a?.textFields, fields.count == 4 else { return }
            let values = fields.map { ($0.text ?? "") }
            fields[3].text = nil
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35) { self.save(values) }
        })
        present(a,animated:true)
    }
    private func save(_ values:[String]) {
        guard ready, !busy, !otherConfiguration else { return }
        let server = values[0].trimmingCharacters(in:.whitespacesAndNewlines)
        let remote = values[1].trimmingCharacters(in:.whitespacesAndNewlines)
        let user = values[2].trimmingCharacters(in:.whitespacesAndNewlines)
        guard !server.isEmpty, !server.contains("://"), !server.contains("/"), !server.contains("@"), !server.contains(" "), !remote.isEmpty, !user.isEmpty,!values[3].isEmpty else {
            notice("Enter the VPN server hostname, remote ID, username and password."); return
        }
        let oldReference = configured ? manager.protocolConfiguration?.passwordReference : nil
        let attributes:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:UUID().uuidString,kSecValueData as String:Data(values[3].utf8),kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,kSecReturnPersistentRef as String:true]
        var item:CFTypeRef?
        let result = SecItemAdd(attributes as CFDictionary,&item)
        guard result == errSecSuccess, let ref = item as? Data else { notice("Could not securely store the VPN password."); return }
        let p = NEVPNProtocolIKEv2()
        p.serverAddress = server; p.remoteIdentifier = remote
        p.username = user; p.passwordReference = ref
        p.authenticationMethod = .none
        p.useExtendedAuthentication = true
        p.disconnectOnSleep = false
        p.enableRevocationCheck = true
        manager.protocolConfiguration = p
        manager.localizedDescription = "HUSH VPN"
        manager.isEnabled = true
        manager.isOnDemandEnabled = false
        busy = true; render()
        manager.saveToPreferences { [weak self] error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false
                if let error = error {
                    self.deleteCredential(ref)
                    self.failure(error)
                    self.refresh()
                } else {
                    if let old = oldReference, old != ref { self.deleteCredential(old) }
                    self.refresh()
                }
            }
        }
    }
    private func deleteCredential(_ ref:Data) {
        let q:[String:Any] = [kSecValuePersistentRef as String:ref,kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service]
        SecItemDelete(q as CFDictionary)
    }
    @objc private func start() {
        guard ready, !busy, configured else { return }
        do { try manager.connection.startVPNTunnel(); render() }
        catch { failure(error) }
    }
    @objc private func stop() {
        guard ready, configured else { return }
        manager.connection.stopVPNTunnel(); render()
    }
    @objc private func deleteConfig() {
        guard ready, configured, !busy else { return }
        let a = UIAlertController(title:"Remove HUSH VPN?",message:"This removes HUSH's VPN configuration and stored VPN password only.",preferredStyle:.alert)
        a.addAction(UIAlertAction(title:"Cancel",style:.cancel))
        a.addAction(UIAlertAction(title:"Remove",style:.destructive) { [weak self] _ in
            guard let self = self else { return }
            let ref = self.manager.protocolConfiguration?.passwordReference
            self.busy = true; self.render()
            self.manager.removeFromPreferences { error in
                DispatchQueue.main.async {
                    self.busy = false
                    if let error = error { self.failure(error) }
                    else if let ref = ref { self.deleteCredential(ref) }
                    self.refresh()
                }
            }
        })
        present(a,animated:true)
    }
}
