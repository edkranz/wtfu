import AlarmKit

/// Throwaway spike: carried on every test alarm so the Live Activity knows which variant it is showing.
nonisolated struct SpikeMetadata: AlarmMetadata {
    var variant: String
}
