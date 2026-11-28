import SwiftUI

struct SignalPathSheetView: View {
    let snapshot: SignalPathSnapshot
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statusBanner

                    VStack(spacing: 0) {
                        stageRow(
                            icon: "doc.badge.gearshape.fill",
                            title: "Source Audio File",
                            subtitle: "\(snapshot.source.codec) • \(snapshot.source.isLossless ? "Lossless" : "Lossy")",
                            detail: sourceDetailString,
                            accent: snapshot.source.isLossless ? AuricTheme.bitPerfectGreen : .orange
                        )

                        connectorLine

                        stageRow(
                            icon: "cpu.fill",
                            title: "Auric Audio Engine",
                            subtitle: snapshot.engine.pcmFormatDescription,
                            detail: engineDetailString,
                            accent: snapshot.engine.bitPerfectModeEnabled ? AuricTheme.bitPerfectGreen : .yellow
                        )

                        connectorLine

                        stageRow(
                            icon: outputIcon,
                            title: snapshot.output.routeName,
                            subtitle: snapshot.output.portDisplayName,
                            detail: "Hardware Session Rate: \(Formatters.formatSampleRate(snapshot.output.sessionSampleRate)) • Latency: \(String(format: "%.1f ms", snapshot.output.outputLatencyMs))",
                            accent: snapshot.output.isUSBAudio ? AuricTheme.bitPerfectGreen : .secondary
                        )
                    }
                    .padding(18)
                    .auricGlassCard(cornerRadius: 20)

                    explanationFooter
                }
                .padding(20)
            }
            .navigationTitle("Signal Path")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var statusBanner: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: snapshot.verification.isBitPerfect ? "checkmark.seal.fill" : "info.circle.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(snapshot.verification.isBitPerfect ? AuricTheme.bitPerfectGreen : .orange)

            VStack(alignment: .leading, spacing: 6) {
                Text(snapshot.verification.isBitPerfect ? "Bit-Perfect Output Verified" : "Signal Path Modified")
                    .font(.headline)

                switch snapshot.verification {
                case .bitPerfect:
                    Text("USB DAC is locked to the track's native \(Formatters.formatSampleRate(snapshot.source.sampleRate)) sample rate with unity gain (1.0) and zero DSP.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                case .compromised(let reasons):
                    ForEach(reasons, id: \.self) { reason in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 5, height: 5)
                            Text(reason)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .auricGlassCard(cornerRadius: 16)
    }

    private func stageRow(
        icon: String,
        title: String,
        subtitle: String,
        detail: String,
        accent: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.16))
                    .frame(width: 42, height: 42)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary.opacity(0.85))
            }
            Spacer(minLength: 0)
        }
    }

    private var connectorLine: some View {
        HStack {
            Rectangle()
                .fill(Color.primary.opacity(0.18))
                .frame(width: 2, height: 24)
                .padding(.leading, 20)
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var sourceDetailString: String {
        var parts: [String] = []
        if let depth = snapshot.source.bitDepth {
            parts.append("\(depth)-bit")
        }
        parts.append(Formatters.formatSampleRate(snapshot.source.sampleRate))
        parts.append("\(snapshot.source.channels) ch")
        if let kbps = snapshot.source.bitrateKbps {
            parts.append("\(kbps) kbps")
        }
        return parts.joined(separator: " • ")
    }

    private var engineDetailString: String {
        var parts: [String] = [
            "Rate: \(Formatters.formatSampleRate(snapshot.engine.processingSampleRate))",
            String(format: "Gain: %.0f%%", snapshot.engine.mixerVolume * 100)
        ]
        if snapshot.engine.replayGainActive { parts.append("ReplayGain ON") }
        if snapshot.engine.eqActive { parts.append("EQ ON") }
        if snapshot.engine.crossfadeActive { parts.append("Crossfade ON") }
        return parts.joined(separator: " • ")
    }

    private var outputIcon: String {
        if snapshot.output.isUSBAudio { return "cable.connector.horizontal" }
        if snapshot.output.isBluetooth { return "airpodspro" }
        if snapshot.output.isAirPlay { return "airplayaudio" }
        return "hifispeaker.fill"
    }

    private var explanationFooter: some View {
        Text("Auric only displays the Bit-Perfect badge when all conditions are met simultaneously: a lossless audio source, an external USB audio interface/DAC, hardware sample rate matching the track, unity mixer volume (1.0), and no EQ, ReplayGain, or crossfade.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
    }
}
