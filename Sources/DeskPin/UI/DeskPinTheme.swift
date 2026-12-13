import AppKit
import SwiftUI

enum DeskPinTheme {
    // MARK: - Adaptive Palette (Warm Paper Light / Espresso Dark)

    static let groundNS = dynamicNSColor(
        light: (0xF4, 0xEF, 0xE6),
        dark: (0x1C, 0x19, 0x17)
    )
    static let ground = Color(nsColor: groundNS)

    static let card = dynamicColor(
        light: (0xFF, 0xFF, 0xFF),
        dark: (0x27, 0x23, 0x20)
    )

    static let surface = dynamicColor(
        light: (0xF2, 0xEC, 0xE2),
        dark: (0x32, 0x2C, 0x28)
    )

    static let surfaceHover = dynamicColor(
        light: (0xE9, 0xE1, 0xD4),
        dark: (0x3B, 0x34, 0x2F)
    )

    static let canvasWell = dynamicColor(
        light: (0xEC, 0xE5, 0xD9),
        dark: (0x20, 0x1D, 0x1A)
    )

    static let border = dynamicColor(
        light: (0xE5, 0xDA, 0xCB),
        dark: (0x3E, 0x37, 0x31)
    )

    static let borderStrong = dynamicColor(
        light: (0xD6, 0xC7, 0xB4),
        dark: (0x54, 0x4A, 0x41)
    )

    static let textPrimary = dynamicColor(
        light: (0x2B, 0x24, 0x1F),
        dark: (0xF5, 0xF0, 0xE8)
    )

    static let textSecondary = dynamicColor(
        light: (0x5E, 0x52, 0x4A),
        dark: (0xB6, 0xAC, 0xA2)
    )

    static let textTertiary = dynamicColor(
        light: (0x69, 0x5D, 0x54),
        dark: (0xA4, 0x99, 0x8F)
    )

    /// Single saturated action hue reserved strictly for actionable controls,
    /// active selections, highlighted screen windows, and enabled switches.
    static let action = dynamicColor(
        light: (0xE8, 0x5A, 0x2A),
        dark: (0xF2, 0x6B, 0x3A)
    )

    static let actionSoft = dynamicColor(
        light: (0xFF, 0xF2, 0xEB),
        dark: (0x3E, 0x24, 0x19)
    )

    static let actionBorder = dynamicColor(
        light: (0xF4, 0xB9, 0xA0),
        dark: (0x7E, 0x3D, 0x24)
    )

    static let success = dynamicColor(
        light: (0x2B, 0x8A, 0x56),
        dark: (0x4C, 0xC3, 0x8A)
    )

    static let danger = dynamicColor(
        light: (0xC9, 0x3B, 0x2B),
        dark: (0xF0, 0x64, 0x55)
    )

    static let dangerSoft = dynamicColor(
        light: (0xFC, 0xED, 0xEB),
        dark: (0x3D, 0x1F, 0x1C)
    )

    static let disabledSurface = dynamicColor(
        light: (0xE8, 0xE1, 0xD6),
        dark: (0x34, 0x2F, 0x2B)
    )

    static let disabledText = dynamicColor(
        light: (0x6D, 0x61, 0x58),
        dark: (0x9C, 0x91, 0x87)
    )

    // MARK: - Geometry Tokens

    static let cardRadius: CGFloat = 16
    static let insetRadius: CGFloat = 12
    static let controlRadius: CGFloat = 10

    // MARK: - Helpers

    private static func dynamicColor(
        light: (Int, Int, Int),
        dark: (Int, Int, Int)
    ) -> Color {
        Color(nsColor: dynamicNSColor(light: light, dark: dark))
    }

    private static func dynamicNSColor(
        light: (Int, Int, Int),
        dark: (Int, Int, Int)
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat(rgb.0) / 255.0,
                green: CGFloat(rgb.1) / 255.0,
                blue: CGFloat(rgb.2) / 255.0,
                alpha: 1.0
            )
        }
    }
}

// MARK: - Button Styles

struct WarmPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .callout.weight(.semibold) : .body.weight(.semibold))
            .foregroundStyle(isEnabled ? Color.white : DeskPinTheme.disabledText)
            .padding(.horizontal, compact ? 12 : 15)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                RoundedRectangle(cornerRadius: DeskPinTheme.controlRadius, style: .continuous)
                    .fill(isEnabled ? DeskPinTheme.action : DeskPinTheme.disabledSurface)
            )
            .opacity(configuration.isPressed && isEnabled ? 0.88 : 1.0)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.985 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

struct WarmSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .callout.weight(.medium) : .body.weight(.medium))
            .foregroundStyle(isEnabled ? DeskPinTheme.textPrimary : DeskPinTheme.disabledText)
            .padding(.horizontal, compact ? 11 : 14)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                RoundedRectangle(cornerRadius: DeskPinTheme.controlRadius, style: .continuous)
                    .fill(configuration.isPressed ? DeskPinTheme.surfaceHover : DeskPinTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DeskPinTheme.controlRadius, style: .continuous)
                    .stroke(DeskPinTheme.border, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed && isEnabled ? 0.985 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

struct WarmDestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .callout.weight(.medium) : .body.weight(.medium))
            .foregroundStyle(isEnabled ? DeskPinTheme.danger : DeskPinTheme.disabledText)
            .padding(.horizontal, compact ? 11 : 14)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                RoundedRectangle(cornerRadius: DeskPinTheme.controlRadius, style: .continuous)
                    .fill(isEnabled ? DeskPinTheme.dangerSoft : DeskPinTheme.disabledSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DeskPinTheme.controlRadius, style: .continuous)
                    .stroke(isEnabled ? DeskPinTheme.danger.opacity(0.32) : DeskPinTheme.border, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed && isEnabled ? 0.985 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

// MARK: - Formatting Helpers

enum DeskPinFormat {
    static func resolution(_ size: CGSize) -> String {
        String(format: "%.0f×%.0f", size.width.rounded(), size.height.rounded())
    }

    static func localizedDisplayName(_ info: DisplayInfo) -> String {
        info.isBuiltIn ? "MacBook 主屏" : info.name
    }
}

// MARK: - Native App Icon Cache

@MainActor
final class AppIconCache {
    static let shared = AppIconCache()
    private var cache: [String: NSImage] = [:]

    func icon(forBundleID bundleID: String) -> NSImage {
        if let cached = cache[bundleID] {
            return cached
        }
        let image: NSImage
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: appURL.path)
        } else {
            image = NSImage(
                systemSymbolName: "macwindow",
                accessibilityDescription: bundleID
            ) ?? NSImage()
        }
        image.size = NSSize(width: 24, height: 24)
        cache[bundleID] = image
        return image
    }
}

extension AppAppearance {
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    var swiftUIColorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
