import AppKit
import SwiftUI

// MARK: - Menü (Popover in der Menüleiste) – kurz gehalten

/// Zustand des Menüs (ohne @State, das ohne Xcode nicht kompiliert).
@MainActor
final class MenuUIState: ObservableObject {
    static let shared = MenuUIState()
    @Published var previewExpanded = false
}

struct MenuSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var ui = MenuUIState.shared
    var onTest: (TestKind) -> Void
    var onOpenSettings: () -> Void
    /// Meldet die echte Höhe, damit das Popover nur dann seine Größe ändert, wenn
    /// sich der Inhalt wirklich ändert (statt bei jedem Öffnen neu zu messen).
    var onSizeChange: (CGSize) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()

            Text(statusText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !settings.launchAtLogin && !settings.loginOffered {
                loginOffer
            }

            // Vorschau eingeklappt – die ganze Zeile ist klickbar, nicht nur der Pfeil
            Button {
                // Ohne Animation: das Popover ändert sonst bei jedem Bild seine Größe (ruckelt)
                ui.previewExpanded.toggle()
            } label: {
                HStack {
                    Label(tr("Vorschau", "Preview"), systemImage: SymbolCatalog.resolve("sparkles"))
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(ui.previewExpanded ? 90 : 0))
                        .animation(.easeOut(duration: 0.15), value: ui.previewExpanded)
                }
                .contentShape(Rectangle())
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
            }
            .buttonStyle(.plain)

            if ui.previewExpanded {
                PreviewGrid(onTest: onTest, compact: true)
            }

            Divider()

            VStack(spacing: 2) {
                menuButton(tr("Einstellungen …", "Settings…"), "gearshape", shortcut: ",", action: onOpenSettings)
                if Updater.shared.isAvailable {
                    menuButton(tr("Nach Updates suchen …", "Check for Updates…"), "arrow.triangle.2.circlepath") {
                        Updater.shared.checkForUpdates()
                    }
                }
                menuButton(tr("PlugPop beenden", "Quit PlugPop"), "power", shortcut: "q") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { g in
            Color.clear.preference(key: MenuSizeKey.self, value: g.size)
        })
        .onPreferenceChange(MenuSizeKey.self) { size in onSizeChange(size) }
    }

    /// Einmaliges Angebot: PlugPop bei der Anmeldung starten (Apple möchte das nicht ungefragt).
    private var loginOffer: some View {
        HStack(spacing: 8) {
            Image(systemName: "power.circle.fill")
                .foregroundStyle(.tint)
            Text(tr("Bei Anmeldung starten?", "Launch at login?"))
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Button(tr("Aktivieren", "Turn On")) {
                settings.launchAtLogin = true
                settings.loginOffered = true
            }
            .controlSize(.small)
            .buttonStyle(.borderedProminent)
            Button {
                settings.loginOffered = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(tr("Nicht mehr fragen", "Don't ask again"))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.accentColor.opacity(0.10)))
    }

    private var statusText: String {
        let corner = settings.position.label.lowercased()
        return tr("Aktiv. Blasen erscheinen \(corner).", "Active. Bubbles appear \(corner).")
    }

    private var header: some View {
        HStack(spacing: 10) {
            AppBadge()
            VStack(alignment: .leading, spacing: 0) {
                Text("PlugPop").font(.system(size: 15, weight: .bold, design: .rounded))
                Text(tr("Anschlüsse elegant sichtbar", "See what you plug in")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private func menuButton(_ title: String, _ symbol: String, shortcut: KeyEquivalent? = nil,
                            action: @escaping () -> Void) -> some View {
        let button = Button(action: action) {
            HStack {
                Label(title, systemImage: SymbolCatalog.resolve(symbol))
                Spacer()
            }
            .contentShape(Rectangle())
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
        }
        .buttonStyle(.plain)
        return Group {
            if let shortcut {
                button.keyboardShortcut(shortcut, modifiers: .command)
            } else {
                button
            }
        }
    }
}

/// Kleines rundes App-Symbol (Seifenblase) für Kopfzeilen.
struct AppBadge: View {
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(red: 0.10, green: 0.49, blue: 0.59),
                                                  Color(red: 0.05, green: 0.29, blue: 0.37)],
                                         startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2).padding(6)
            Ellipse().fill(Color.white.opacity(0.9))
                .frame(width: 5, height: 3.5)
                .rotationEffect(.degrees(-35))
                .offset(x: -4, y: -5)
        }
        .frame(width: 30, height: 30)
    }
}

/// Farbiger, weicher Hintergrund hinter den Vorschau-Kacheln. Liquid Glass lebt davon,
/// dass etwas dahinter liegt, das es bricht – auf einer flachen grauen Fläche wirkt es grau.
struct GlassBackdrop: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ZStack {
            LinearGradient(colors: [Color(red: 0.16, green: 0.42, blue: 0.50),
                                    Color(red: 0.30, green: 0.30, blue: 0.56)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(red: 0.40, green: 0.85, blue: 0.90).opacity(0.55))
                .frame(width: 170).blur(radius: 40).offset(x: -130, y: -50)
            Circle().fill(Color(red: 0.85, green: 0.60, blue: 0.95).opacity(0.55))
                .frame(width: 190).blur(radius: 45).offset(x: 140, y: 60)
            Circle().fill(Color.white.opacity(0.25))
                .frame(width: 120).blur(radius: 35).offset(x: 20, y: -70)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
    }
}

/// Test-Buttons als Raster aus Mini-Seifenblasen.
struct PreviewGrid: View {
    var onTest: (TestKind) -> Void
    var compact = false

    var body: some View {
        #if compiler(>=6.2)
        if !compact, #available(macOS 26.0, *) {
            // Ein Container für alle Glas-Kacheln: Apple rendert sie dann gemeinsam (schneller, einheitliches Licht)
            GlassEffectContainer(spacing: 12) { grid }
        } else {
            grid
        }
        #else
        grid
        #endif
    }

    private var grid: some View {
        // Grid statt LazyVGrid: alles auf einmal fertig gelayoutet, kein Nachladen beim Aufklappen
        Grid(horizontalSpacing: compact ? 6 : 12, verticalSpacing: compact ? 8 : 12) {
            ForEach(0..<rows, id: \.self) { row in
                GridRow {
                    ForEach(kinds(in: row)) { kind in
                        Button { onTest(kind) } label: {
                            PreviewTile(kind: kind, compact: compact)
                        }
                        .buttonStyle(TileButtonStyle())
                        .help(kind.label)
                    }
                }
            }
        }
    }

    private static let perRow = 4
    private var rows: Int { (TestKind.allCases.count + Self.perRow - 1) / Self.perRow }
    private func kinds(in row: Int) -> [TestKind] {
        Array(TestKind.allCases.dropFirst(row * Self.perRow).prefix(Self.perRow))
    }
}

/// Eine Kachel: kleine Seifenblase mit Symbol und Beschriftung.
struct PreviewTile: View {
    let kind: TestKind
    let compact: Bool

    var body: some View {
        let bubbleSize: CGFloat = compact ? 40 : 54
        VStack(spacing: compact ? 4 : 8) {
            MiniBubble(symbol: kind.symbol, size: bubbleSize)
            Text(kind.label)
                .font(.system(size: compact ? 10 : 11.5, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(compact ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.white))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 6 : 12)
        .padding(.horizontal, 4)
        .modifier(TileGlass(cornerRadius: compact ? 10 : 14, glass: !compact))
        .contentShape(RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous))
    }
}

/// Kachel-Hintergrund: Liquid Glass ab macOS 26, sonst eine zarte Fläche.
struct TileGlass: ViewModifier {
    let cornerRadius: CGFloat
    /// Im Menü aus: acht Glasflächen im Popover kosten zu viel Leistung.
    var glass = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if glass, #available(macOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            fallback(content, shape)
        }
        #else
        fallback(content, shape)
        #endif
    }

    private func fallback(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .background(shape.fill(Color.primary.opacity(0.05)))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}

/// Leichte, gezeichnete Mini-Seifenblase für die Vorschau (ohne Glas-Effekte,
/// damit das Aufklappen im Menü flüssig bleibt).
struct MiniBubble: View {
    let symbol: String
    let size: CGFloat

    var body: some View {
        ZStack {
            // Klarer Glasfilm: Mitte fast durchsichtig, Rand getönt – wie die großen Blasen
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 0.55, green: 0.80, blue: 0.86).opacity(0.22),
                             Color(red: 0.30, green: 0.60, blue: 0.72).opacity(0.42),
                             Color(red: 0.34, green: 0.48, blue: 0.78).opacity(0.70)],
                    center: UnitPoint(x: 0.42, y: 0.38), startRadius: 0, endRadius: size * 0.52))
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.02, green: 0.10, blue: 0.16).opacity(0.35), .clear],
                                     center: .center, startRadius: 0, endRadius: size * 0.32))
            // Spiegelnde Lichtkante oben links
            Circle()
                .trim(from: 0.52, to: 0.76)
                .stroke(Color.white.opacity(0.85),
                        style: StrokeStyle(lineWidth: max(1, size * 0.03), lineCap: .round))
                .frame(width: size * 0.84, height: size * 0.84)
            // Lila Schillerbogen unten rechts
            Circle()
                .trim(from: 0.05, to: 0.27)
                .stroke(Color(red: 0.82, green: 0.68, blue: 0.95),
                        style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .frame(width: size * 0.78, height: size * 0.78)
            Ellipse()
                .fill(Color.white.opacity(0.95))
                .frame(width: size * 0.15, height: size * 0.09)
                .rotationEffect(.degrees(-35))
                .offset(x: -size * 0.19, y: -size * 0.25)
            Image(systemName: SymbolCatalog.resolve(symbol))
                .font(.system(size: size * 0.32, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 1.2, y: 0.5)
            // Regenbogen-Saum und weißer Glasrand
            Circle()
                .strokeBorder(AngularGradient(colors: [Color(red: 0.45, green: 0.95, blue: 1.0),
                                                       Color(red: 0.85, green: 0.70, blue: 1.0),
                                                       Color(red: 1.0, green: 0.62, blue: 0.84),
                                                       Color(red: 0.45, green: 0.95, blue: 1.0)],
                                              center: .center),
                              lineWidth: 1.2)
                .padding(-0.6)
            Circle().strokeBorder(
                LinearGradient(colors: [Color.white, Color.white.opacity(0.6), Color.white.opacity(0.9)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: max(1.5, size * 0.045))
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 2.5, y: 1)
    }
}

/// Leichtes Eindrücken beim Klicken.
struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Einstellungsfenster (Tabs oben wie in Apple-Apps)

/// Einheitlicher Rahmen für alle Tabs: gruppiertes Formular, feste Breite.
struct SettingsPane<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Form { content() }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(width: 480)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct GeneralPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var updater = Updater.shared

    var body: some View {
        SettingsPane {
            Section {
                Toggle(tr("Bei Anmeldung starten", "Launch at login"), isOn: $settings.launchAtLogin)
                if let hint = settings.loginHint {
                    Text(hint).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                if updater.isAvailable {
                    Toggle(tr("Automatisch nach Updates suchen", "Check for updates automatically"),
                           isOn: $updater.automaticChecks)
                    LabeledContent(tr("Version \(Updater.versionString)", "Version \(Updater.versionString)")) {
                        Button(tr("Jetzt suchen", "Check Now")) { updater.checkForUpdates() }
                    }
                } else {
                    LabeledContent(tr("Version", "Version"), value: Updater.versionString)
                }
            } footer: {
                Text(tr("Die Sprache folgt der Systemsprache (Deutsch oder Englisch).",
                        "The language follows your system language (English or German)."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct BubblesPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        SettingsPane {
            Section {
                Picker(tr("Position", "Position"), selection: $settings.position) {
                    ForEach(BubbleCorner.allCases) { Text($0.label).tag($0) }
                }
                Picker(tr("Stil", "Style"), selection: $settings.bubbleStyle) {
                    ForEach(BubbleStyle.allCases) { Text($0.label).tag($0) }
                }
            }
            Section {
                Picker(tr("Größe", "Size"), selection: $settings.bubbleSize) {
                    ForEach(BubbleSize.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                LabeledContent {
                    HStack(spacing: 10) {
                        Slider(value: $settings.duration, in: 1.0...10.0, step: 0.5)
                            .frame(width: 170)
                            .labelsHidden()
                        Text(String(format: "%.1f s", settings.duration))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                } label: {
                    // Erklärung als zweite Zeile wie in den Systemeinstellungen (statt Fußzeile mit Lücke)
                    Text(tr("Anzeigedauer", "Display time"))
                    Text(tr("Länger sichtbar = steigt höher", "Longer = floats higher"))
                }
            }
            Section {
                Toggle(tr("Platz-Geräusch", "Pop sound"), isOn: $settings.soundEnabled)
                Toggle(tr("Trackpad-Haptik", "Trackpad haptics"), isOn: $settings.hapticEnabled)
            }
        }
    }
}

struct DetectionPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        SettingsPane {
            Section {
                Toggle(tr("Bluetooth-Geräte", "Bluetooth devices"), isOn: $settings.bluetoothEnabled)
                Toggle(tr("Beim Abstecken anzeigen", "Show when unplugged"), isOn: $settings.showDisconnects)
            } footer: {
                Text(tr("USB, Thunderbolt, Laufwerke, Bildschirme, Ladekabel und Kopfhörer werden immer erkannt.",
                        "USB, Thunderbolt, drives, displays, chargers and headphones are always detected."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle(tr("Im Vollbild ausblenden", "Hide in full screen"), isOn: $settings.hideInFullscreen)
            } footer: {
                Text(tr("Keine Blasen bei Präsentationen, Filmen und Spielen im Vollbild.",
                        "No bubbles during full-screen presentations, movies and games."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct PreviewPane: View {
    var onTest: (TestKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Klicke auf ein Gerät, um seine Blase zu sehen.",
                    "Click a device to see its bubble."))
                .font(.callout)
                .foregroundStyle(.secondary)
            PreviewGrid(onTest: onTest)
                .padding(10)
                .background(GlassBackdrop())
        }
        .padding(20)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Einstellungsfenster mit Symbol-Tabs in der Werkzeugleiste (wie Safari, Mail, Notizen).
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: AppSettings
    private let onTest: (TestKind) -> Void

    init(settings: AppSettings, onTest: @escaping (TestKind) -> Void) {
        self.settings = settings
        self.onTest = onTest
    }

    func show() {
        if window == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            tabs.addTabViewItem(item(GeneralPane(settings: settings),
                                     tr("Allgemein", "General"), "gearshape"))
            tabs.addTabViewItem(item(BubblesPane(settings: settings),
                                     tr("Blasen", "Bubbles"), "bubbles.and.sparkles"))
            tabs.addTabViewItem(item(DetectionPane(settings: settings),
                                     tr("Erkennung", "Detection"), "cable.connector"))
            tabs.addTabViewItem(item(PreviewPane(onTest: onTest),
                                     tr("Vorschau", "Preview"), "sparkles"))
            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable]
            w.toolbarStyle = .preference
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func item<V: View>(_ view: V, _ title: String, _ symbol: String) -> NSTabViewItem {
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        hosting.title = title
        let item = NSTabViewItem(viewController: hosting)
        item.label = title
        item.image = NSImage(systemSymbolName: SymbolCatalog.resolve(symbol), accessibilityDescription: title)
        return item
    }
}
