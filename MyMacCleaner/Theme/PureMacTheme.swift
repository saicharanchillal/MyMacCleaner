import SwiftUI
#if os(macOS)
import AppKit
#endif

// MARK: - Apple Native Visual System (macOS Liquid Glass + Semantic Materials)

enum AppleStyle {
    static let cardRadius: CGFloat = 12
    static let controlRadius: CGFloat = 8
    static let sectionSpacing: CGFloat = 20
    static let gridSpacing: CGFloat = 12
}

// MARK: - Liquid Glass & Native Surface Modifiers

extension View {
    /// Applies a genuine macOS Liquid Glass button style on macOS 26+, falling back cleanly
    /// to standard bordered / borderedProminent controls on macOS 15.
    @ViewBuilder
    func appleGlassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }

    /// Subtle native macOS surface card matching System Settings & Storage views.
    func appleSurfaceCard(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: AppleStyle.cardRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            }
            .overlay {
                RoundedRectangle(cornerRadius: AppleStyle.cardRadius, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
            }
    }

    /// Applies an interactive Liquid Glass capsule/rounded surface on macOS 26+ with clean fallback.
    @ViewBuilder
    func appleGlassSurface(
        cornerRadius: CGFloat = 12,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = {
                var glass: Glass = .regular
                if let tint {
                    glass = glass.tint(tint)
                }
                if interactive {
                    glass = glass.interactive()
                }
                return glass
            }()
            self.glassEffect(
                base,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        } else {
            self
                .background {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.regularMaterial)
                    if let tint {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(tint.opacity(0.10))
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.4), lineWidth: 0.5)
                }
        }
    }

    /// Applies circular Liquid Glass styling for focal gauges and medallions.
    @ViewBuilder
    func appleGlassCircle(interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = {
                var glass: Glass = .regular
                if let tint {
                    glass = glass.tint(tint)
                }
                if interactive {
                    glass = glass.interactive()
                }
                return glass
            }()
            self.glassEffect(base, in: Circle())
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle().strokeBorder(Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 0.5)
                }
        }
    }

    /// Applies Liquid Glass capsule styling for status chips & floating feedback banners.
    @ViewBuilder
    func appleGlassCapsule(interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = {
                var glass: Glass = .regular
                if let tint {
                    glass = glass.tint(tint)
                }
                if interactive {
                    glass = glass.interactive()
                }
                return glass
            }()
            self.glassEffect(base, in: Capsule())
        } else {
            self
                .background {
                    Capsule().fill(.ultraThinMaterial)
                    if let tint {
                        Capsule().fill(tint.opacity(0.12))
                    }
                }
                .overlay {
                    Capsule().strokeBorder(Color(nsColor: .separatorColor).opacity(0.4), lineWidth: 0.5)
                }
        }
    }

    /// Floating Liquid Glass action bar styled per Apple macOS Liquid Glass guidelines.
    func floatingGlassBar() -> some View {
        self
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .appleGlassCapsule()
            .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
    }
}

// MARK: - Liquid Glass Container (Groups adjacent glass controls for seamless optical blending)

struct AppleGlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

// MARK: - Subtle Semantic Sidebar Icon (System Settings Style)

struct SidebarSymbolIcon: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

// MARK: - Legacy Compatibility Wrapper (clean Apple single-tint rendering)

struct ModuleIconBadge: View {
    let systemImage: String
    let colors: [Color]
    var size: CGFloat = 28

    var body: some View {
        SidebarSymbolIcon(systemImage: systemImage, tint: colors.first ?? .accentColor, size: size)
    }
}

// MARK: - Crisp Native Section Header

struct ModuleHeaderView: View {
    let module: NavigationModule
    var trailing: AnyView? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SidebarSymbolIcon(systemImage: module.systemImage, tint: module.primaryAccent, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(module.rawValue)
                    .font(.title2.weight(.semibold))
                Text(module.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let trailing {
                trailing
            }
        }
    }
}

// MARK: - Native Status Pill

struct StatusPill: View {
    let text: String
    var color: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.12), in: Capsule())
    }
}

/// Tinted Liquid Glass capsule pill for focal headers, dashboards, and hero banners.
/// Avoid using inside dense scrolling list rows per Apple's Liquid Glass guidelines.
struct GlassStatusPill: View {
    let text: String
    var color: Color = .secondary
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .appleGlassCapsule(tint: color.opacity(0.18))
    }
}

// MARK: - Clean Native Empty State

struct NativeEmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var buttonTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            if let buttonTitle, let action {
                Button(buttonTitle, action: action)
                    .appleGlassButton(prominent: true)
                    .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Native Progress Ring (Clean Precision Gauge)

struct PrecisionRingGauge: View {
    let progress: Double
    var lineWidth: CGFloat = 10
    var tint: Color = .accentColor
    var size: CGFloat = 148
    @ViewBuilder var center: () -> AnyView

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.45), value: progress)

            center()
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Native macOS Glass Card (Legacy alias mapped to clean Apple card)

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = AppleStyle.cardRadius
    var padding: CGFloat = 14
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.5)
            }
    }
}

// MARK: - Native macOS Window Background (No AI Neon Gradients)

struct ModuleAmbientBackground: View {
    let module: NavigationModule

    var body: some View {
        Color(nsColor: .windowBackgroundColor)
            .ignoresSafeArea()
    }
}

// MARK: - Space Lens Treemap Helper

struct TreemapRect: Identifiable {
    let id: String
    let node: StorageNode
    let rect: CGRect
}

enum TreemapLayout {
    static func compute(nodes: [StorageNode], in bounds: CGRect) -> [TreemapRect] {
        let filtered = nodes.filter { $0.sizeBytes > 0 }.sorted { $0.sizeBytes > $1.sizeBytes }
        guard !filtered.isEmpty, bounds.width > 8, bounds.height > 8 else { return [] }
        let total = filtered.reduce(0.0) { $0 + Double($1.sizeBytes) }
        guard total > 0 else { return [] }
        var out: [TreemapRect] = []
        sliceAndDice(entries: filtered, total: total, rect: bounds, out: &out)
        return out
    }

    private static func sliceAndDice(entries: [StorageNode], total: Double, rect: CGRect, out: inout [TreemapRect]) {
        if entries.isEmpty { return }
        if entries.count == 1 {
            out.append(TreemapRect(id: entries[0].id, node: entries[0], rect: rect))
            return
        }

        var sum = 0.0
        var splitIndex = 0
        for (idx, item) in entries.enumerated() {
            sum += Double(item.sizeBytes)
            splitIndex = idx + 1
            if sum >= total / 2.0 { break }
        }
        if splitIndex >= entries.count { splitIndex = entries.count - 1 }

        let first = Array(entries[0..<splitIndex])
        let second = Array(entries[splitIndex..<entries.count])
        let firstRatio = CGFloat(sum / total)

        let firstRect: CGRect
        let secondRect: CGRect
        if rect.width >= rect.height {
            let w1 = rect.width * firstRatio
            firstRect = CGRect(x: rect.minX, y: rect.minY, width: w1, height: rect.height)
            secondRect = CGRect(x: rect.minX + w1, y: rect.minY, width: rect.width - w1, height: rect.height)
        } else {
            let h1 = rect.height * firstRatio
            firstRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h1)
            secondRect = CGRect(x: rect.minX, y: rect.minY + h1, width: rect.width, height: rect.height - h1)
        }

        sliceAndDice(entries: first, total: sum, rect: firstRect, out: &out)
        sliceAndDice(entries: second, total: total - sum, rect: secondRect, out: &out)
    }
}
