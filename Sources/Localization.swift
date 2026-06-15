import Foundation

/// Slår opp en oversettelse i Localizable.strings.
/// Engelsk er utviklingsspråk/nøkkel; norsk (nb) er et tillegg.
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }
