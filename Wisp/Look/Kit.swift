import SwiftUI

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.93 : 1).animation(.spring(duration: 0.3, bounce: 0.45), value: configuration.isPressed)
    }
}

/// A switch whose whole row is the button. The switch only shows the state, so a tap anywhere along the row always counts.
struct RowSwitch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle(); Demo.say("SWITCH \(c.isOn)") } label: {
            HStack(spacing: 12) {
                c.label.frame(maxWidth: .infinity, alignment: .leading)
                Toggle("", isOn: .constant(c.isOn)).toggleStyle(.switch).labelsHidden().allowsHitTesting(false).animation(.spring(duration: 0.3), value: c.isOn)
            }.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label }.toggleStyle(.switch) }
    }
}

/// Full-screen content placed by exact position from the top left corner. It never changes the size or place of anything beside it.
struct Stage<C: View>: View {
    @ViewBuilder var content: C
    var body: some View { Color.clear.allowsHitTesting(false).overlay(alignment: .topLeading) { content }.ignoresSafeArea() }
}

extension View {
    /// Glass that sits over web pages, a little more solid so text stays readable on anything.
    /// `ink` colours it, as far as `much`.
    @MainActor func pageGlass<S: Shape>(_ shape: S, _ solid: Double = 0.32, _ ink: Color? = nil, _ much: Double = 1) -> some View {
        let plain = Style.shared.pane.opacity(solid)
        return glassEffect(.regular.tint(ink.map { much >= 1 ? $0 : plain.mix(with: $0, by: max(0, much)) } ?? plain).interactive(), in: shape)
    }
    func glass<S: Shape>(_ shape: S, tint: Color? = nil) -> some View { glassEffect(tint.map { .regular.tint($0).interactive() } ?? .regular.interactive(), in: shape) }
    /// Animates a change even when the rest of the screen is being swapped without one.
    func springs<V: Equatable>(_ a: Animation, on v: V) -> some View { transaction(value: v) { $0.disablesAnimations = false; $0.animation = a } }
    /// Slides in from below, one after another.
    func arrive(_ order: Int, _ on: Bool) -> some View {
        opacity(on ? 1 : 0).offset(y: on ? 0 : 24).blur(radius: on ? 0 : 6)
            .animation(.spring(duration: 0.75, bounce: 0.24).delay(Double(min(order, 10)) * 0.05), value: on)
    }
}

/// A round glass button.
struct Orb: View {
    var icon: String, label: String
    var size: CGFloat = 54
    var badge: String? = nil
    var seen = 1.0              // how much of the icon shows
    var faded = false           // the icon is gone but the glass stays, while it melts into something else
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Group {
                if let badge { Text(badge).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).padding(.horizontal, 6).padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(lineWidth: 1.7)) }
                else { Image(systemName: icon).font(.system(size: size * 0.35, weight: .medium)).contentTransition(.symbolEffect(.replace)) }
            }
            .foregroundStyle(.primary).fixedSize().opacity(faded ? 0 : 1).scaleEffect(faded ? 0.4 : 1).blur(radius: faded ? 5 : 0)
            .opacity(seen).scaleEffect(0.6 + 0.4 * seen).blur(radius: 4 * (1 - seen))
            .frame(width: size, height: size).contentShape(.circle)
        }
        .buttonStyle(Press()).accessibilityLabel(label)
    }
}

/// A site's icon in a soft tile, or its first letter until the icon arrives.
struct SiteIcon: View {
    var url: URL?
    var size: CGFloat = 30
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        Group {
            if let i = Icons.shared.icon(url) {
                Image(uiImage: i).resizable().interpolation(.high).scaledToFill().frame(width: size, height: size).background(.white).clipShape(shape).transition(.opacity)
            } else {
                let name = url.map(Address.siteName) ?? "?"
                Text(String(name.prefix(1))).font(.system(size: size * 0.5, weight: .semibold, design: Style.shared.lettering.design)).foregroundStyle(.white)
                    .frame(width: size, height: size).background(shape.fill(LinearGradient(colors: Self.pair(name), startPoint: .top, endPoint: .bottom)))
            }
        }
        .animation(.easeOut(duration: 0.3), value: Icons.shared.icon(url) != nil)
        .accessibilityHidden(true)
    }
    private static func pair(_ s: String) -> [Color] {
        let h = Double(s.unicodeScalars.reduce(7) { ($0 * 31 + Int($1.value)) % 360 }) / 360
        return [Color(hue: h, saturation: 0.42, brightness: 0.80), Color(hue: h, saturation: 0.58, brightness: 0.60)]
    }
}

/// Specks of light that drift upward, and burst where you touch.
@MainActor
final class Motes {
    static let shared = Motes()
    struct P { var x, y, vx, vy, born, life, size: Double }
    var burst: [P] = []
    func pop(_ p: CGPoint, _ n: Int = 14, force: Double = 70) {
        let now = Date.now.timeIntervalSinceReferenceDate
        burst.removeAll { now - $0.born > $0.life }
        guard burst.count < 300 else { return }
        for _ in 0..<n {
            let a = Double.random(in: 0...(2 * .pi)), v = Double.random(in: 0.25...1) * force
            burst.append(P(x: p.x, y: p.y, vx: cos(a) * v, vy: sin(a) * v - force * 0.4, born: now, life: .random(in: 0.7...1.7), size: .random(in: 1...3.2)))
        }
    }
}
struct MoteField: View {
    var color: Color
    var drift = true
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: paused)) { tl in
            Canvas { g, s in
                let now = tl.date.timeIntervalSinceReferenceDate
                func dot(_ x: Double, _ y: Double, _ r: Double, _ a: Double) {
                    g.fill(Path(ellipseIn: CGRect(x: x - r * 2.8, y: y - r * 2.8, width: r * 5.6, height: r * 5.6)), with: .color(color.opacity(0.14 * a)))
                    g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(0.95 * a)))
                }
                if drift, !still {
                    for i in 0..<26 {
                        let k = Double(i), a = (k * 0.61803).truncatingRemainder(dividingBy: 1), b = (k * 0.75487).truncatingRemainder(dividingBy: 1)
                        let p = (now * (0.012 + 0.016 * b) * (0.4 + 0.6 * Style.shared.motion) + a).truncatingRemainder(dividingBy: 1)
                        dot((b + 0.035 * sin(now * (0.25 + a * 0.3) + k)) * s.width, (1.04 - p * 1.1) * s.height, 0.8 + 1.7 * a * b, sin(p * .pi) * (0.55 + 0.45 * sin(now * (0.8 + a) + k * 2)))
                    }
                }
                for p in Motes.shared.burst {
                    let t = now - p.born, k = t / p.life
                    guard k >= 0, k < 1 else { continue }
                    let slow = (1 - exp(-t * 2.4)) / 2.4
                    dot(p.x + p.vx * slow, p.y + p.vy * slow + 10 * t * t, p.size * (1 - k), 1 - k)
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A thread of light that runs around the bar while a page loads.
struct LightThread: View {
    var progress: Double
    var active: Bool
    var color: Color
    var body: some View {
        ZStack {
            Capsule().trim(from: 0, to: active ? max(0.04, progress) : 1).stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            Capsule().trim(from: 0, to: active ? max(0.04, progress) : 1).stroke(color.opacity(0.55), style: StrokeStyle(lineWidth: 6, lineCap: .round)).blur(radius: 5)
        }
        .rotationEffect(.degrees(180))
        .opacity(active ? 1 : 0)
        .animation(.smooth(duration: 0.45), value: progress)
        .animation(.easeOut(duration: 0.6), value: active)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// What is on Marvin's mind, as a picture. When he has something to offer it says so, and you can tap it.
struct ThoughtView: View {
    var thought: Marvin.Thought
    var tap: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.soft(); tap() }) {
            HStack(spacing: 9) {
                Group { if let u = thought.site { SiteIcon(url: u, size: 24) } else { Image(systemName: thought.icon).font(.system(size: 17, weight: .semibold)).frame(minWidth: 22) } }
                    .id(thought.site?.absoluteString ?? thought.icon).transition(.scale(scale: 0.5).combined(with: .opacity))
                if !thought.label.isEmpty { Text(thought.label.count > 27 ? thought.label.prefix(25).trimmingCharacters(in: .whitespaces) + "…" : thought.label).label(15, .semibold).lineLimit(1).fixedSize() }
            }
            .padding(.horizontal, thought.label.isEmpty ? 11 : 16).frame(minWidth: 44).frame(height: 44).contentShape(.capsule)
        }
        .buttonStyle(Press()).pageGlass(.capsule, 0.5)
        .allowsHitTesting(thought.tappable)
        .accessibilityHidden(!thought.tappable).accessibilityLabel(thought.label.isEmpty ? "Suggestion" : thought.label).accessibilityIdentifier("thought")
    }
}

/// Marvin's face at button size, in the colour of the text around it.
struct Face: View {
    var size: CGFloat = 26
    var body: some View { MarvinStill(weight: 1.2).frame(width: size * 1.36, height: size * 1.36).frame(width: size, height: size) }
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}
@MainActor func share(_ items: [Any]) {
    let v = UIActivityViewController(activityItems: items, applicationActivities: nil)
    guard let top = Ask.top else { return }
    v.popoverPresentationController?.sourceView = top.view
    v.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
    top.present(v, animated: true)
}
