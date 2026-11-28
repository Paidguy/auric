import SwiftUI

struct SignalPathSheetView: View {
    let snapshot: SignalPathSnapshot
    @Environment(\.dismiss) private var dismiss

    private var qualityTitle: String {
        if snapshot.source.isLossless {
            let isHiRes = (snapshot.source.bitDepth ?? 16) > 16 || snapshot.source.sampleRate > 48_000
            return isHiRes ? "Hi-Res Lossless" : "Lossless"
        }
        return snapshot.source.codec
    }

    private var resolutionSummary: String {
        var parts: [String] = []
        if let depth = snapshot.source.bitDepth {
            parts.append("\(depth)-bit")
        }
        parts.append(Formatters.formatSampleRate(snapshot.source.sampleRate))
        return parts.joined(separator: " / ")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(uiColor: .secondarySystemFill))
                                .frame(width: 48, height: 48)
                            Image(systemName: "waveform")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(snapshot.source.isLossless ? AuricTheme.appleMusicRed : .secondary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(qualityTitle)
                                .font(.headline)
                            Text("\(snapshot.source.codec) · \(resolutionSummary)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Playback") {
                    LabeledContent("Format", value: snapshot.source.codec)
                    LabeledContent("Resolution", value: resolutionSummary)
                    if let kbps = snapshot.source.bitrateKbps {
                        LabeledContent("Bitrate", value: "\(kbps) kbps")
                    }
                    LabeledContent("Output", value: snapshot.output.routeName)
                    if snapshot.verification.isBitPerfect {
                        LabeledContent("Bit-Perfect", value: "Active")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Audio Quality")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
