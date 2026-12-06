import SwiftUI

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
            )
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

extension PresetStatus {
    var color: Color {
        switch self {
        case .available: return .green
        case .notOffered: return .red
        case .needsVirtualDisplay: return .orange
        case .virtualDisplay: return .purple
        case .unknown: return .gray
        }
    }
}

struct StatusBadge: View {
    let status: PresetStatus

    var body: some View {
        Label(status.label, systemImage: status.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(status.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(status.color.opacity(0.12)))
    }
}

struct TagBadge: View {
    let text: String
    var color: Color = .accentColor

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 170, alignment: .leading)
            Text(value)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .font(.callout)
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            if let subtitle {
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Shared display picker bound to the service's selection.
struct DisplayPicker: View {
    @EnvironmentObject var service: DisplayService

    var body: some View {
        Picker("Display", selection: $service.selectedDisplayID) {
            ForEach(service.displays) { d in
                Text(d.isBuiltin ? "\(d.name) (integrato)" : d.name).tag(Optional(d.id))
            }
        }
        .frame(maxWidth: 380)
    }
}

/// Logical → framebuffer → panel, drawn to a common scale.
struct PipelineDiagram: View {
    let pipeline: RenderPipeline

    private let boxWidth: Double = 150
    private let boxHeight: Double = 100

    var body: some View {
        let widest = Double(max(pipeline.logical.width, pipeline.framebuffer.width, pipeline.physical?.width ?? 0, 1))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                stage(title: "Risoluzione logica", subtitle: "Spazio di lavoro (punti)",
                      size: pipeline.logical, widest: widest, color: .blue)
                arrow(String(format: "rendering ×%.2f", pipeline.renderScale))
                stage(title: "Framebuffer", subtitle: "Pixel renderizzati dalla GPU",
                      size: pipeline.framebuffer, widest: widest, color: .purple)
                arrow(pipeline.outputScale.map { String(format: "uscita ×%.2f", $0) } ?? "?")
                if let physical = pipeline.physical {
                    stage(title: "Pannello fisico", subtitle: "Pixel reali del display",
                          size: physical, widest: widest, color: .green)
                } else {
                    VStack {
                        Image(systemName: "questionmark.square.dashed").font(.largeTitle)
                        Text("Pannello sconosciuto").font(.caption)
                    }
                    .frame(width: boxWidth)
                }
            }
            HStack(spacing: 6) {
                Image(systemName: pipeline.isPixelExact ? "checkmark.circle" : "arrow.down.right.and.arrow.up.left")
                Text(pipeline.scalerDescription)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if let ppp = pipeline.physicalPixelsPerPoint {
                Text(String(format: "Pixel fisici per punto: %.2f  (Retina \"vera\" = 2,00)", ppp))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func stage(title: String, subtitle: String, size: PixelSize, widest: Double, color: Color) -> some View {
        let fraction = Double(size.width) / widest
        let w = max(boxWidth * fraction, 12)
        let h = min(w / max(size.aspect, 0.1), boxHeight)
        return VStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(color.opacity(0.15))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(color, lineWidth: 1.5)
                )
                .frame(width: w, height: h)
                .frame(width: boxWidth, height: boxHeight, alignment: .bottom)
            Text(title).font(.caption.weight(.semibold))
            Text(size.description).font(.system(.callout, design: .monospaced))
            Text(subtitle).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(width: boxWidth)
    }

    private func arrow(_ label: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: "arrow.right").font(.title3).foregroundStyle(.secondary)
            Text(label).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.bottom, 50)
    }
}
