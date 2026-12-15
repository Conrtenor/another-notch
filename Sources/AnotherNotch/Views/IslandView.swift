import AnotherNotchCore
import SwiftUI

/// Draws the island (and the split bubble) inside the transparent panel.
///
/// The shape and the content move separately, the way Apple's island does: the black
/// shape springs to its new size, the old content fades out at once, and the new content,
/// already laid out at its final size, blurs and scales in once the shape has mostly arrived.
/// Content is never stretched or wiped by the moving edge.
struct IslandView: View {
    let controller: IslandController
    /// The presentation the last change started from, to pick the grow or shrink spring.
    @State private var previous: Presentation = .hidden
    /// True from a split's start until its merge has played out. The rest of the time the bubble and
    /// neck aren't drawn at all, so no other animation can ever show them.
    @State private var bubbleLive = false
    @State private var pressed = false
    /// The last frame a corner pill had on screen: hidden, it pulls back into this pill's end.
    @State private var lastShown: CGRect = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let p = controller.presentation
        let main = controller.local(controller.mainFrame)
        let bubble = controller.bubbleFrame.map(controller.local)
        let flush = controller.isFlush
        let floor = flush ? IslandGeometry.notchRect(controller.screen).map(controller.local) : nil
        // A corner pill grows out of a dot at its rounded end, like the iPhone Duo's island, instead
        // of out of the corner point; a flush island grows from the notch as before.
        let end: IslandMotion.PillEnd? = flush ? nil : (controller.origin == .cornerRight ? .right : .left)
        let shown = main.width > 0 && main.height > 0
        let shapeRect = end != nil && !shown ? (lastShown == .zero ? controller.local(controller.restingPillFrame) : lastShown) : main
        let outline = IslandOutline(rect: shapeRect, radius: radius(for: p, height: shapeRect.height), flush: flush,
                                    floor: floor, emerge: end != nil && !shown ? 0 : 1, end: end)
        // A split ending (the bubble drawing back into the island) gets a slower spring of its own: on the
        // shrink spring the bubble was swallowed in a few frames and read as a pop.
        let spring = reduceMotion ? IslandStyle.reduced
            : previous.isSplit && !p.isSplit ? IslandStyle.retreat
            : IslandMotion.grows(from: previous, to: p) ? IslandStyle.grow : IslandStyle.shrink

        // Hidden, the bubble is a disc at the island's top middle, where no corner can ever show it.
        let inset = flush ? IslandStyle.notchTopRadius : 0
        // With no island showing (a corner pill shrinks to a dot) it's nothing at the dot, or it shows.
        let d = shown ? max(0, min(main.height, main.width) - 2) : 0
        let hiddenBubble = CGRect(x: shapeRect.midX - d / 2, y: flush ? shapeRect.minY : shapeRect.midY - d / 2,
                                  width: d, height: d)
        let b = bubble ?? hiddenBubble

        ZStack(alignment: .topLeading) {
            Color.clear

            if !reduceMotion {
                LiquidBridge(island: main, bubble: b, inset: inset)
                    .fill(Color.black)
                    .opacity(bubbleLive || p.isSplit ? 1 : 0)
                    .animation(nil, value: bubbleLive)
            }

            BubbleDisc(rect: b).fill(Color.black) // fully black when drawn, never faded
                .opacity(bubbleLive || p.isSplit ? 1 : 0)
                .animation(nil, value: bubbleLive)
            if case .split(_, let bubbleActivity) = p {
                BubbleContent(activity: bubbleActivity)
                    .position(x: b.midX, y: b.midY)
                    .transition(Self.contentTransition)
            }

            ZStack(alignment: .topLeading) {
                outline.fill(Color.black)

                content(for: p, height: main.height)
                    .frame(width: main.width, height: main.height)
                    .offset(x: main.minX, y: main.minY)
                    .transaction { $0.animation = nil } // laid out at its final place, never stretched
                    .id(caseID(p))
                    .transition(reduceMotion ? .opacity : Self.contentTransition)
                    .mask(outline.fill(Color.black))

                // In Dark Mode a black island melts into dark windows; a faint neutral line keeps
                // its edge, like Apple's island. One line around the island,
                // the neck and the bubble together, so it follows the liquid join. On a notch it fades
                // out toward the top, so it never runs along the screen's real edge.
                if colorScheme == .dark, showsKeyLine(p) {
                    IslandSilhouette(island: outline, bubble: bubbleLive || p.isSplit ? b : CGRect(x: b.midX, y: b.midY, width: 0, height: 0),
                                     neck: !reduceMotion)
                        .stroke(IslandStyle.keyLine, lineWidth: IslandStyle.keyLineWidth)
                        .mask { if flush { keyLineFade(top: controller.local(controller.screen.frame).minY) } else { Color.black } }
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .scaleEffect(feedbackScale(p), anchor: UnitPoint(x: main.midX / max(controller.panelFrame.width, 1), y: 0))
            .animation(IslandStyle.press, value: pressed)
            .animation(IslandStyle.grow, value: controller.pointerInside)
        }
        .onChange(of: main) { _, new in if new.width > 0, new.height > 0 { lastShown = new } }
        .frame(width: controller.panelFrame.width, height: controller.panelFrame.height, alignment: .topLeading)
        .contentShape(outline)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in if !pressed { pressed = true } }
            .onEnded { _ in
                pressed = false
                controller.send(.clickedIsland)
            })
        .animation(spring, value: p)
        .onChange(of: p) { old, new in
            previous = new
            if new.isSplit {
                bubbleLive = true
            } else if old.isSplit {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { // the retreat spring has settled
                    if !controller.presentation.isSplit { bubbleLive = false }
                }
            }
        }
    }

    private static let contentTransition = AnyTransition.asymmetric(
        insertion: .modifier(active: Materialize(amount: 1), identity: Materialize(amount: 0)).animation(IslandStyle.contentIn),
        removal: .modifier(active: Materialize(amount: 1), identity: Materialize(amount: 0)).animation(IslandStyle.contentOut))

    /// Press squish and hover lift, both from the top edge so the island stays attached to it.
    private func feedbackScale(_ p: Presentation) -> CGFloat {
        guard !reduceMotion else { return 1 }
        if pressed { return IslandStyle.pressedScale }
        if case .compact = p, controller.pointerInside { return IslandStyle.hoverScale }
        return 1
    }

    /// Clear down to just below the top fillets, then fading in: the panel-sized mask for a notch's key line.
    private func keyLineFade(top: CGFloat) -> some View {
        let h = max(controller.panelFrame.height, 1)
        let start = min(1, max(0, (top + IslandStyle.keyLineFadeStart) / h))
        let end = min(1, max(start, (top + IslandStyle.keyLineFadeEnd) / h))
        return LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: start),
                                      .init(color: .black, location: end), .init(color: .black, location: 1)],
                              startPoint: .top, endPoint: .bottom)
            .frame(width: controller.panelFrame.width, height: controller.panelFrame.height)
    }

    private func showsKeyLine(_ p: Presentation) -> Bool {
        switch p {
        case .hidden, .idleNotch, .tucked: return false // the resting island is just a shape
        case .compact, .expanded, .alert, .split: return true
        }
    }

    private func radius(for p: Presentation, height: CGFloat) -> CGFloat {
        if case .expanded = p { return IslandStyle.expandedRadius }
        return controller.isFlush ? IslandStyle.notchBottomRadius : height / 2
    }

    @ViewBuilder
    private func content(for p: Presentation, height: CGFloat) -> some View {
        let topInset = controller.isFlush ? controller.screen.safeTopInset : 0
        switch p {
        case .compact(let a):
            // Artwork as far from the side as from the top and bottom (past the notch's top fillet).
            CompactContent(activity: a, edge: (controller.isFlush ? IslandStyle.notchTopRadius : 0)
                + (height - CompactContent.artworkSize) / 2)
        case .alert(let a), .split(let a, _):
            AlertContent(activity: a)
        case .expanded(let a):
            ExpandedContent(activity: a, topInset: topInset, command: { controller.onMediaCommand?($0) },
                            openApp: { controller.openPlayingApp() })
        case .hidden, .idleNotch, .tucked:
            Color.clear
        }
    }

    /// Identity per presentation kind so content cross-fades only when the kind changes.
    private func caseID(_ p: Presentation) -> String {
        switch p {
        case .hidden: "hidden"
        case .idleNotch: "idle"
        case .tucked: "tucked"
        case .compact: "compact"
        case .expanded: "expanded"
        case .alert(let a), .split(let a, _): "alert-\(a.kind)"
        }
    }
}

private extension Presentation {
    var isSplit: Bool { if case .split = self { true } else { false } }
}

/// The bubble's disc. A shape rather than a frame and offset, so its whole rect springs with the island
/// (a frame-and-offset circle snapped away instead of sliding back under the island).
private struct BubbleDisc: Shape {
    var rect: CGRect

    var animatableData: AnimatablePair<CGPoint.AnimatableData, CGSize.AnimatableData> {
        get { AnimatablePair(rect.origin.animatableData, rect.size.animatableData) }
        set {
            rect = CGRect(x: newValue.first.first, y: newValue.first.second,
                          width: max(0, newValue.second.first), height: max(0, newValue.second.second))
        }
    }

    func path(in _: CGRect) -> Path { Path(ellipseIn: rect) }
}

/// Content coming or going: blurred, slightly smaller, transparent at amount 1.
private struct Materialize: ViewModifier {
    var amount: CGFloat
    func body(content: Content) -> some View {
        content
            .blur(radius: 8 * amount)
            .scaleEffect(1 - 0.08 * amount, anchor: .top)
            .opacity(1 - amount)
    }
}
