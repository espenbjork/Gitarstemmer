import Foundation

/// En enkelt streng i en stemming. `midi` brukes til å regne ut frekvens.
struct GuitarString: Hashable {
    let letter: String   // visningsbokstav, f.eks. "E", "A♭"
    let octave: Int      // skiller lav E2 fra høy E4
    let midi: Int        // MIDI-notenummer (A4 = 69)

    /// Frekvens i Hz med A4 = 440.
    var frequency: Double { 440.0 * pow(2.0, (Double(midi) - 69.0) / 12.0) }
}

struct Tuning: Identifiable, Hashable {
    let id: Int
    let name: String              // engelsk nøkkel/standard
    let strings: [GuitarString]   // lav → høy

    /// Lokalisert visningsnavn (engelsk er nøkkel; norsk via Localizable.strings).
    var displayName: String { NSLocalizedString(name, comment: "") }
}

enum Tunings {
    private static func s(_ l: String, _ o: Int, _ m: Int) -> GuitarString {
        GuitarString(letter: l, octave: o, midi: m)
    }

    /// Primært: standard, drop D, og halvtoner opp/ned. Pluss noen vanlige bonusstemminger.
    static let all: [Tuning] = [
        Tuning(id: 0, name: "Standard E",
               strings: [s("E",2,40), s("A",2,45), s("D",3,50), s("G",3,55), s("B",3,59), s("E",4,64)]),
        Tuning(id: 1, name: "½ down – E♭",
               strings: [s("E♭",2,39), s("A♭",2,44), s("D♭",3,49), s("G♭",3,54), s("B♭",3,58), s("E♭",4,63)]),
        Tuning(id: 2, name: "½ up – F",
               strings: [s("F",2,41), s("B♭",2,46), s("E♭",3,51), s("A♭",3,56), s("C",4,60), s("F",4,65)]),
        Tuning(id: 3, name: "Drop D",
               strings: [s("D",2,38), s("A",2,45), s("D",3,50), s("G",3,55), s("B",3,59), s("E",4,64)]),
        Tuning(id: 4, name: "Drop D ½ down – Drop D♭",
               strings: [s("D♭",2,37), s("A♭",2,44), s("D♭",3,49), s("G♭",3,54), s("B♭",3,58), s("E♭",4,63)]),
        Tuning(id: 5, name: "Drop D ½ up – Drop D♯",
               strings: [s("D♯",2,39), s("A♯",2,46), s("D♯",3,51), s("G♯",3,56), s("C",4,60), s("F",4,65)]),
        Tuning(id: 6, name: "1 down – D",
               strings: [s("D",2,38), s("G",2,43), s("C",3,48), s("F",3,53), s("A",3,57), s("D",4,62)]),
        Tuning(id: 7, name: "Drop C",
               strings: [s("C",2,36), s("G",2,43), s("C",3,48), s("F",3,53), s("A",3,57), s("D",4,62)]),
        Tuning(id: 8, name: "DADGAD",
               strings: [s("D",2,38), s("A",2,45), s("D",3,50), s("G",3,55), s("A",3,57), s("D",4,62)]),
        Tuning(id: 9, name: "Open G",
               strings: [s("D",2,38), s("G",2,43), s("D",3,50), s("G",3,55), s("B",3,59), s("D",4,62)]),
    ]
}
