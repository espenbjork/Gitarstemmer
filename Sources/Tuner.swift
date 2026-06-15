import AppKit
import AVFoundation
import AudioToolbox
import Combine
import CoreAudio
import Foundation

enum TuneState { case idle, green, yellow, red }

/// Resultat fra én pitch-måling.
private struct Detection {
    let freq: Double      // Hz, eller -1 hvis ingen tone
    let clarity: Float    // 0...1, hvor "tonal"/periodisk signalet er
    let rms: Float        // signalnivå
}

/// Lyd-motor + pitch-deteksjon + UI-tilstand.
final class Tuner: ObservableObject {
    // MARK: Publisert UI-tilstand
    @Published var inputDevices: [AudioInputDevice] = []
    @Published var selectedDeviceID: AudioDeviceID = 0
    @Published var tuningIndex: Int = 0
    @Published var running = false
    @Published var permissionDenied = false

    @Published var hasReading = false
    @Published var noteLetter = "–"
    @Published var octave: Int? = nil
    @Published var detectedHz: Double = 0
    @Published var targetHz: Double = 0
    @Published var cents: Double = 0
    @Published var level: Float = 0
    @Published var state: TuneState = .idle
    @Published var statusText = L("Ready")

    // Menylinje-avlesning (tone + vinklet pil, grønn når i stem)
    @Published var menuNote = ""
    @Published var menuActive = false
    @Published var menuInTune = false
    @Published var menuImage = NSImage()
    private var menuArrow = ""
    private var lastInTune = 0.0
    private let greenHold = 0.5

    // MARK: Innstillinger
    let greenCents = 5.0      // ± innenfor = grønt (vanlig feilmargin)
    let yellowCents = 15.0    // ± innenfor = gult, ellers rødt
    private let minFreq = 60.0
    private let maxFreq = 1100.0
    private let rmsMin: Float = 0.008
    private let clarityMin: Float = 0.5
    private let pickK: Float = 0.9
    private let smooth = 0.25
    private let windowSize = 4096

    // MARK: Internt
    private let engine = AVAudioEngine()
    private let analysisQueue = DispatchQueue(label: "gitarstemmer.analysis", qos: .userInitiated)
    private var ring: [Float]
    private var lastAnalysis = CFAbsoluteTimeGetCurrent()
    private var sampleRate: Double = 44100
    private var emaFreq: Double = 0
    private var lastGood = CFAbsoluteTimeGetCurrent()

    var tuning: Tuning { Tunings.all[min(max(tuningIndex, 0), Tunings.all.count - 1)] }

    init() { ring = [Float](repeating: 0, count: windowSize) }

    // MARK: Offentlig API (kalles fra UI på main)

    func refreshDevices() {
        inputDevices = AudioDevices.inputDevices()
        if selectedDeviceID == 0 || !inputDevices.contains(where: { $0.id == selectedDeviceID }) {
            selectedDeviceID = AudioDevices.defaultInputDevice() ?? inputDevices.first?.id ?? 0
        }
    }

    func toggle() { running ? stop() : start() }

    func start() {
        refreshDevices()
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                if granted {
                    self.beginEngine()
                } else {
                    self.permissionDenied = true
                    self.statusText = L("Microphone access denied")
                }
            }
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
        level = 0
        statusText = L("Stopped")
        resetReading()
    }

    func selectDevice(_ id: AudioDeviceID) {
        selectedDeviceID = id
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        do { try configureAndStart() }
        catch { statusText = String(format: L("Switch failed: %@"), error.localizedDescription) }
    }

    func changeTuning(_ i: Int) {
        tuningIndex = i
        emaFreq = 0
        resetReading()
    }

    // MARK: Motor

    private func beginEngine() {
        permissionDenied = false
        do {
            try configureAndStart()
            running = true
            statusText = L("Play an open string…")
            state = .idle
            resetReading()
        } catch {
            statusText = String(format: L("Couldn't start: %@"), error.localizedDescription)
        }
    }

    private func configureAndStart() throws {
        let input = engine.inputNode

        // Tving HAL-enheten til valgt lydinngang (intern/ekstern/lydkort).
        if selectedDeviceID != 0, let unit = input.audioUnit {
            var dev = selectedDeviceID
            AudioUnitSetProperty(unit,
                                 kAudioOutputUnitProperty_CurrentDevice,
                                 kAudioUnitScope_Global, 0,
                                 &dev, UInt32(MemoryLayout<AudioDeviceID>.size))
        }

        let format = input.inputFormat(forBus: 0)
        sampleRate = format.sampleRate > 0 ? format.sampleRate : 44100
        ring = [Float](repeating: 0, count: windowSize)
        emaFreq = 0
        lastGood = CFAbsoluteTimeGetCurrent()

        input.installTap(onBus: 0, bufferSize: UInt32(windowSize), format: format) { [weak self] buffer, _ in
            self?.handle(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    /// Kjøres på lyd-tråden. Vedlikeholder et glidende vindu og dispatcher analyse.
    private func handle(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return }
        let ch = channels[0]
        let n = windowSize

        if frames >= n {
            for i in 0..<n { ring[i] = ch[frames - n + i] }
        } else {
            for i in 0..<(n - frames) { ring[i] = ring[i + frames] }
            for i in 0..<frames { ring[n - frames + i] = ch[i] }
        }

        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastAnalysis >= 0.04 else { return }   // ~25 målinger/sek
        lastAnalysis = now

        let snapshot = ring
        let sr = sampleRate
        let minF = minFreq, maxF = maxFreq, rmsM = rmsMin, pk = pickK
        analysisQueue.async {
            let result = Tuner.detect(snapshot, sampleRate: sr,
                                      minFreq: minF, maxFreq: maxF, rmsMin: rmsM, pickK: pk)
            DispatchQueue.main.async { [weak self] in self?.apply(result) }
        }
    }

    /// Kjøres på main. Glatting, strengdeteksjon og UI-oppdatering.
    private func apply(_ d: Detection) {
        level = Float(min(1.0, Double(d.rms) * 12.0))
        let now = CFAbsoluteTimeGetCurrent()

        if d.freq < 0 || d.clarity < clarityMin {
            if now - lastGood > 0.9 { resetReading() }
            return
        }
        lastGood = now

        emaFreq = emaFreq > 0 ? emaFreq * (1 - smooth) + d.freq * smooth : d.freq
        let f = emaFreq

        // Finn nærmeste streng i valgt stemming (auto-deteksjon).
        var best: GuitarString?
        var bestCents = 0.0
        var bestAbs = Double.greatestFiniteMagnitude
        for s in tuning.strings {
            let c = 1200 * log2(f / s.frequency)
            if abs(c) < bestAbs { bestAbs = abs(c); bestCents = c; best = s }
        }
        guard let str = best else { return }

        let a = abs(bestCents)
        hasReading = true
        noteLetter = str.letter
        octave = str.octave
        targetHz = str.frequency
        detectedHz = f
        cents = bestCents

        if a <= greenCents {
            state = .green
            statusText = L("In tune ✓")
        } else if bestCents < 0 {                       // for lav → stem opp
            state = a <= yellowCents ? .yellow : .red
            statusText = a <= yellowCents ? L("Almost – tune up ▲") : L("Too low – tune up ▲")
        } else {                                        // for høy → stem ned
            state = a <= yellowCents ? .yellow : .red
            statusText = a <= yellowCents ? L("Almost – tune down ▼") : L("Too high – tune down ▼")
        }

        // Menylinje: grønn straks den er i stem, og hold grønt et lite øyeblikk
        // (latch) så det er lett å fange selv om tonen vaker rundt null.
        let inTuneNow = a <= greenCents
        if inTuneNow { lastInTune = now }
        let showGreen = inTuneNow || (now - lastInTune) <= greenHold
        let arrow: String
        if showGreen { arrow = "—" }                                     // i stem → rett strek
        else if bestCents < 0 { arrow = a <= yellowCents ? "↗" : "↑" }   // for lav → opp
        else { arrow = a <= yellowCents ? "↘" : "↓" }                    // for høy → ned
        updateMenu(note: str.letter, arrow: arrow, inTune: showGreen, active: true)
    }

    private func resetReading() {
        hasReading = false
        noteLetter = "–"
        octave = nil
        detectedHz = 0
        cents = 0
        state = .idle
        emaFreq = 0
        if running { statusText = L("Play an open string…") }
        updateMenu(note: "", arrow: "", inTune: false, active: false)
    }

    private func updateMenu(note: String, arrow: String, inTune: Bool, active: Bool) {
        let changed = menuNote != note || menuArrow != arrow
            || menuInTune != inTune || menuActive != active
        if menuNote != note { menuNote = note }
        if menuArrow != arrow { menuArrow = arrow }
        if menuInTune != inTune { menuInTune = inTune }
        if menuActive != active { menuActive = active }
        if changed {
            menuImage = active
                ? Tuner.renderMenuImage(text: "\(note) \(arrow)", inTune: inTune)
                : NSImage()
        }
    }

    /// Tegner menylinje-teksten som bilde, slik at grønn (= i stem) faktisk vises.
    private static func renderMenuImage(text: String, inTune: Bool) -> NSImage {
        let font = NSFont.menuBarFont(ofSize: 0)
        let color: NSColor = inTune ? .systemGreen : .labelColor
        let attr = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        var size = attr.size()
        size.width = ceil(size.width)
        size.height = ceil(size.height)
        let image = NSImage(size: size)
        image.lockFocus()
        attr.draw(at: .zero)
        image.unlockFocus()
        image.isTemplate = !inTune   // ikke i stem: følg menylinjefargen (auto lys/mørk)
        return image
    }

    // MARK: Pitch-deteksjon (McLeod / NSDF, begrenset til gitarområdet)

    private static func detect(_ b: [Float], sampleRate sr: Double,
                               minFreq: Double, maxFreq: Double,
                               rmsMin: Float, pickK: Float) -> Detection {
        let n = b.count
        var sum: Float = 0
        for i in 0..<n { sum += b[i] * b[i] }
        let rms = (sum / Float(n)).squareRoot()
        if rms < rmsMin { return Detection(freq: -1, clarity: 0, rms: rms) }

        let minLag = max(2, Int(sr / maxFreq))
        let maxLag = min(n - 1, Int(sr / minFreq))
        if maxLag <= minLag { return Detection(freq: -1, clarity: 0, rms: rms) }

        // Normalisert kvadrert differansefunksjon (NSDF).
        var nsdf = [Float](repeating: 0, count: maxLag + 1)
        for tau in minLag...maxLag {
            var acf: Float = 0
            var m: Float = 0
            let limit = n - tau
            var i = 0
            while i < limit {
                let a = b[i]
                let c = b[i + tau]
                acf += a * c
                m += a * a + c * c
                i += 1
            }
            nsdf[tau] = m > 0 ? (2 * acf) / m : 0
        }

        // Topp-plukking: hopp over sentral-loben, finn lokale maks i positive områder.
        var tau = minLag
        while tau <= maxLag && nsdf[tau] > 0 { tau += 1 }
        var peaks: [Int] = []
        var maxVal: Float = 0
        while tau <= maxLag {
            if nsdf[tau] > 0 {
                var lm = tau
                while tau <= maxLag && nsdf[tau] > 0 {
                    if nsdf[tau] > nsdf[lm] { lm = tau }
                    tau += 1
                }
                peaks.append(lm)
                if nsdf[lm] > maxVal { maxVal = nsdf[lm] }
            } else {
                tau += 1
            }
        }
        if peaks.isEmpty || maxVal <= 0 { return Detection(freq: -1, clarity: 0, rms: rms) }

        // Velg første topp over terskel (gir grunntone, unngår oktavfeil).
        let threshold = pickK * maxVal
        let chosen = peaks.first(where: { nsdf[$0] >= threshold }) ?? peaks[0]

        // Parabolsk interpolasjon for sub-sample presisjon.
        var t = Double(chosen)
        if chosen > minLag && chosen < maxLag {
            let x1 = nsdf[chosen - 1], x2 = nsdf[chosen], x3 = nsdf[chosen + 1]
            let denom = (x1 + x3 - 2 * x2) / 2
            let num = (x3 - x1) / 2
            if denom != 0 { t = Double(chosen) - Double(num / (2 * denom)) }
        }

        return Detection(freq: sr / t, clarity: nsdf[chosen], rms: rms)
    }
}
