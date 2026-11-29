import SwiftUI

struct SignalPathSheetView: View {
    let snapshot: SignalPathSnapshot
    @Environment(\.dismiss) private var dismiss

    private var statusColor: Color {
        switch snapshot.verification {
        case .bitPerfect:
            return AuricTheme.bitPerfectGreen
        case .losslessDirect:
            return AuricTheme.hiResGold
        case .compromised:
            return AuricTheme.appleMusicRed
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(statusColor.opacity(0.16))
                                .frame(width: 46, height: 46)
                            Image(systemName: snapshot.verification.isBitPerfect ? "checkmark.seal.fill" : "waveform.path.ecg")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(statusColor)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(snapshot.verification.badgeText)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(snapshot.verification.headline)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("1. Source File") {
                    LabeledContent("Codec", value: snapshot.source.codec.uppercased())
                    LabeledContent("Resolution", value: snapshot.source.resolutionSummary)
                    if let kbps = snapshot.source.bitrateKbps {
                        LabeledContent("Bitrate", value: "\(kbps) kbps")
                    }
                    LabeledContent("Encoding", value: snapshot.source.isLossless ? "Lossless PCM" : "Lossy Compressed")
                }

                Section("2. Auric 64-Bit Audio Engine") {
                    LabeledContent("Bit-Perfect Bypass", value: snapshot.engine.bitPerfectBypassActive ? "Active" : "Disabled")
                    LabeledContent("Engine Sample Rate", value: Formatters.formatSampleRate(snapshot.engine.processingSampleRate))
                    LabeledContent("Mixer Gain", value: snapshot.engine.mixerUnityGain ? "Unity (0.0 dB)" : String(format: "%+.1f dB", snapshot.engine.appliedReplayGainDb))
                    LabeledContent("6-Band Parametric EQ", value: snapshot.engine.eqActive ? snapshot.engine.eqPresetName : "Bypassed")
                    LabeledContent("Transition Mode", value: snapshot.engine.crossfadeActive ? "Dual-Deck Crossfade" : (snapshot.engine.gaplessActive ? "Sample-Accurate Gapless" : "Standard"))
                }

                Section("3. Hardware Output") {
                    LabeledContent("Output Device", value: snapshot.output.routeName)
                    LabeledContent("Connection", value: snapshot.output.portTypeDescription)
                    LabeledContent("Hardware Sample Rate", value: Formatters.formatSampleRate(snapshot.output.hardwareSampleRate))
                    LabeledContent("Output Latency", value: String(format: "%.1f ms (Buffer: %.0f ms)", snapshot.output.outputLatencyMs, snapshot.output.ioBufferDurationMs))
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Signal Path")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .auricSheetPresentation()
    }
}

