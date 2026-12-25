import SwiftUI
import WeComGroupDockCore

extension OperationProgress {
    var percentage: String { "\(Int((fraction * 100).rounded()))%" }
}

struct GlassProgressBarView: View {
    let progress: OperationProgress
    @Environment(\.glassTheme) private var theme
    private var color: Color { progress.isComplete ? .green : theme.accent }
    let stop: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 7) {
                Group {
                    if progress.isComplete {
                        Image(systemName: "checkmark.circle.fill")
                    } else if progress.kind == .save {
                        Image(systemName: "arrow.down.to.line")
                    } else if reduce {
                        Image(systemName: "arrow.triangle.2.circlepath")
                    } else {
                        RotatingCrawlIcon()
                    }
                }.foregroundStyle(color)
                Text(progress.title).font(Glass.control).fixedSize()
                if let detail = progress.detail {
                    Text(detail).font(Glass.meta).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).help(detail)
                }
                Spacer(minLength: 0)
                Text(progress.percentage).font(Glass.control).monospacedDigit().fixedSize()
                if !progress.isComplete { IconButton("停止", "xmark", size: 19, action: stop) }
            }.frame(height: 19)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Glass.capsule.fill(Color.primary.opacity(0.08))
                        .overlay(Glass.capsule.strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.07),
                                                            lineWidth: 0.5))
                    Glass.capsule.fill(color)
                        .overlay(LinearGradient(colors: [.white.opacity(0.23), .clear], startPoint: .top, endPoint: .bottom))
                        .overlay { if !reduce && !progress.isComplete { Sheen() } }
                        .clipShape(Glass.capsule)
                        .frame(width: proxy.size.width * progress.fraction)
                        .shadow(color: color.opacity(0.26), radius: 4, y: 0)
                        .animation(reduce ? nil : Glass.spring, value: progress.fraction)
                }
            }.frame(height: 6)
        }.padding(.horizontal, 11).padding(.vertical, 8).glassCard(12)
            .accessibilityElement(children: .contain).accessibilityValue(progress.percentage)
            .transition(reduce ? .opacity : .opacity.combined(with: .offset(y: -5)))
    }

    private struct RotatingCrawlIcon: View {
        @State private var rotating = false
        var body: some View {
            Image(systemName: "arrow.triangle.2.circlepath")
                .rotationEffect(.degrees(rotating ? 360 : 0))
                .onAppear {
                    withAnimation(.linear(duration: 3).repeatForever(autoreverses: false)) { rotating = true }
                }
        }
    }

    // The reflection and icon animate independently of the measured fill width.
    private struct Sheen: View {
        @State private var moving = false
        var body: some View {
            GeometryReader { proxy in
                LinearGradient(colors: [.clear, .white.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 70).offset(x: moving ? proxy.size.width : -70)
                    .onAppear { withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { moving = true } }
            }
        }
    }
}

struct ProgressRing: View {
    let progress: OperationProgress
    @Environment(\.glassTheme) private var theme
    private var color: Color { progress.isComplete ? .green : theme.accent }
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        Circle().stroke(Color.primary.opacity(0.13), lineWidth: 2.5)
            .overlay(Circle().trim(from: 0, to: progress.fraction).stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90)).animation(reduce ? nil : Glass.spring, value: progress.fraction))
            .frame(width: 16, height: 16)
    }
}
