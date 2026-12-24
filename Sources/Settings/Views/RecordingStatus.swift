import SwiftUI

struct RecordingStatus: View {
    let preferences: ClipboardPreferences
    var body: some View {
        if let until = preferences.pausedUntil, until > Date() {
            Button { preferences.resume() } label: {
                Label("Resume", systemImage: "pause.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            .buttonStyle(.plain)
            .help("Recording paused until " + until.formatted(date: .omitted, time: .shortened))
        }
    }
}
