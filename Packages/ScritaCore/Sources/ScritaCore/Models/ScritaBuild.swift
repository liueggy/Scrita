import Foundation

/// Read the same version Xcode embeds in the installed app, including in diagnostics.
public enum ScritaBuild {
    public static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    public static let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "local"
    public static let displayVersion = "\(version) (\(build))"
    static let userAgent = "Scrita/\(version)"
}
