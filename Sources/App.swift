import SwiftUI
import AppKit

@main
struct GitarStemmerApp: App {
    @StateObject private var tuner = Tuner()

    var body: some Scene {
        Window("Gitarstemmer", id: "main") {
            ContentView()
                .environmentObject(tuner)
                .frame(width: 320, height: 480)
                .onAppear { tuner.refreshDevices() }
        }
        .defaultSize(width: 320, height: 480)
        .windowResizability(.contentSize)

        // Avlesning i menylinjen. Innstillinger gjøres fortsatt i vinduet.
        MenuBarExtra {
            MenuContent(tuner: tuner)
        } label: {
            MenuLabel(tuner: tuner)
        }
    }
}

/// Selve avlesningen i menylinjen: tone + vinklet pil (vinkel = avstand).
struct MenuLabel: View {
    @ObservedObject var tuner: Tuner
    var body: some View {
        if tuner.menuActive {
            Image(nsImage: tuner.menuImage)
                .renderingMode(tuner.menuInTune ? .original : .template)
        } else {
            Image(systemName: "tuningfork")
        }
    }
}

/// Menyen som åpnes ved klikk. Holder seg enkel – alt stilles inn i appvinduet.
struct MenuContent: View {
    @ObservedObject var tuner: Tuner
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if tuner.menuActive {
            Text("\(tuner.menuNote)   \(tuner.cents >= 0 ? "+" : "")\(Int(tuner.cents.rounded()))¢   ·   \(String(format: "%.1f", tuner.detectedHz)) Hz")
        } else {
            Text(verbatim: tuner.running ? L("Play a string …") : L("Not running"))
        }
        Divider()
        Button(tuner.running ? LocalizedStringKey("Stop") : LocalizedStringKey("Start")) { tuner.toggle() }
        Button("Open Gitarstemmer") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }
        Divider()
        Button("Quit Gitarstemmer") { NSApplication.shared.terminate(nil) }
    }
}

extension TuneState {
    var color: Color {
        switch self {
        case .green:  return Color(red: 0.15, green: 0.82, blue: 0.48)
        case .yellow: return Color(red: 0.96, green: 0.77, blue: 0.26)
        case .red:    return Color(red: 0.94, green: 0.34, blue: 0.23)
        case .idle:   return Color.gray.opacity(0.45)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var tuner: Tuner

    private var upActive: Bool { tuner.hasReading && tuner.state != .green && tuner.cents < 0 }
    private var dnActive: Bool { tuner.hasReading && tuner.state != .green && tuner.cents > 0 }
    private var dimArrow: Color { Color.gray.opacity(0.22) }

    var body: some View {
        VStack(spacing: 12) {

            // Valg av inngang og stemming
            HStack(spacing: 8) {
                Picker("", selection: $tuner.selectedDeviceID) {
                    ForEach(tuner.inputDevices) { d in Text(d.name).tag(d.id) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .onChange(of: tuner.selectedDeviceID) { _, new in tuner.selectDevice(new) }

                Picker("", selection: $tuner.tuningIndex) {
                    ForEach(Tunings.all) { t in Text(t.displayName).tag(t.id) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .onChange(of: tuner.tuningIndex) { _, new in tuner.changeTuning(new) }
            }

            // Pil opp (stem opp)
            Text("▲")
                .font(.system(size: 26))
                .foregroundStyle(upActive ? tuner.state.color : dimArrow)
                .shadow(color: upActive ? tuner.state.color.opacity(0.6) : .clear, radius: 10)

            // Stor strengbokstav + oktav
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(tuner.hasReading ? tuner.noteLetter : "–")
                    .font(.system(size: 74, weight: .heavy, design: .default))
                    .foregroundStyle(tuner.hasReading ? tuner.state.color : Color.gray.opacity(0.35))
                if tuner.hasReading, let o = tuner.octave {
                    Text("\(o)")
                        .font(.system(size: 24, weight: .semibold, design: .default))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 84)

            Text(tuner.hasReading ? String(format: L("Target: %.2f Hz"), tuner.targetHz)
                                  : L("Pluck a single open string"))
                .font(.caption)
                .foregroundStyle(.secondary)

            // Cent-måler
            MeterView(cents: tuner.cents,
                      color: tuner.state.color,
                      active: tuner.hasReading)
                .frame(height: 22)
                .padding(.horizontal, 4)
            HStack {
                Text("♭").foregroundStyle(.secondary)
                Spacer()
                Text("♯").foregroundStyle(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 2)

            // Målt frekvens + cent
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(tuner.hasReading ? String(format: "%.1f", tuner.detectedHz) : "––")
                        .font(.system(size: 26, weight: .bold, design: .default))
                        .monospacedDigit()
                    Text("Hz").font(.caption).foregroundStyle(.secondary)
                }
                Text(tuner.hasReading ? String(format: "%+.0f¢", tuner.cents) : "")
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 50, alignment: .trailing)
            }

            // Pil ned (stem ned)
            Text("▼")
                .font(.system(size: 26))
                .foregroundStyle(dnActive ? tuner.state.color : dimArrow)
                .shadow(color: dnActive ? tuner.state.color.opacity(0.6) : .clear, radius: 10)

            Text(tuner.statusText)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tuner.hasReading ? tuner.state.color : .secondary)
                .frame(height: 16)

            // Nivåmåler
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.2))
                    Capsule()
                        .fill(LinearGradient(colors: [Color(red:0.2,green:0.7,blue:0.45),
                                                      Color(red:0.35,green:0.85,blue:0.6)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * CGFloat(tuner.level))
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 2)

            Button(action: { tuner.toggle() }) {
                Text(tuner.running ? LocalizedStringKey("Stop") : LocalizedStringKey("Start"))
                    .font(.system(size: 15, weight: .bold))
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(tuner.running ? .gray : .green)

            if tuner.permissionDenied {
                Text("Allow microphone access in System Settings → Privacy & Security → Microphone, then restart.")
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
    }
}

/// Horisontal cent-måler: senterlinje + farget nål som flyttes etter avvik.
struct MeterView: View {
    let cents: Double
    let color: Color
    let active: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let clamped = max(-50.0, min(50.0, cents))
            let dx = CGFloat(clamped / 50.0) * (w / 2 - 8)
            ZStack {
                Capsule()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 4)
                Rectangle()
                    .fill(Color.gray.opacity(0.5))
                    .frame(width: 2, height: 16)
                RoundedRectangle(cornerRadius: 3)
                    .fill(active ? color : Color.gray.opacity(0.5))
                    .frame(width: 10, height: 22)
                    .offset(x: active ? dx : 0)
                    .shadow(color: active ? color.opacity(0.6) : .clear, radius: 8)
                    .animation(.easeOut(duration: 0.07), value: dx)
            }
            .frame(width: w, height: 22)
        }
    }
}
