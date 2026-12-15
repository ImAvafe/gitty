import Cocoa
import FlutterMacOS
import Security

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    NativeChannel.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// `gitdash/native` (lib/github/native.dart): the Keychain, opening links
/// and the app's appearance, without a package for each.
enum NativeChannel {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "gitdash/native", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "keychainLoad":
        result(Keychain.load())
      case "keychainSave":
        guard let token = call.arguments as? String else {
          return result(FlutterError(code: "bad_args", message: "No token", details: nil))
        }
        let status = Keychain.save(token)
        if status == errSecSuccess {
          result(nil)
        } else {
          result(FlutterError(code: "keychain", message: Keychain.message(status), details: nil))
        }
      case "keychainDelete":
        Keychain.delete()
        result(nil)
      case "openUrl":
        guard let string = call.arguments as? String, let url = URL(string: string) else {
          return result(FlutterError(code: "bad_args", message: "Not a URL", details: nil))
        }
        NSWorkspace.shared.open(url)
        result(nil)
      case "setAppearance":
        switch call.arguments as? String {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// The GitHub token, a generic password in the login keychain.
enum Keychain {
  private static let base: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "io.github.imavafe.gitdash",
    kSecAttrAccount as String: "github-token",
  ]

  static func load() -> String? {
    var query = base
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }

  static func save(_ token: String) -> OSStatus {
    let data = Data(token.utf8)
    let status = SecItemUpdate(
      base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if status != errSecItemNotFound { return status }
    var add = base
    add[kSecValueData as String] = data
    return SecItemAdd(add as CFDictionary, nil)
  }

  static func delete() {
    SecItemDelete(base as CFDictionary)
  }

  static func message(_ status: OSStatus) -> String {
    (SecCopyErrorMessageString(status, nil) as String?) ?? "Keychain error \(status)"
  }
}
