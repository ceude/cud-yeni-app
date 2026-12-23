import SceneKit
import SwiftUI
import UIKit

/// One sewing step after the other as a film in the round: it plays by itself, and a finger can turn it at any moment.
struct FilmPlayer: View {
    var bag: BagPattern, voice: BookVoice
    /// How many of the steps may be watched.
    var open: Int
    @State var at: Int
    @Binding var design: Design
    /// Asked for a step that comes with the full version.
    var unlock: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @StateObject private var box = FilmBox()
    @State private var playing = false
    @State private var ended = false
    @State private var slow = false
    @State private var shown = false
    @State private var awake = true
    @State private var held = false
    @State private var asked = 0

    private var stage: FilmStage { box.stage }
    private var total: Int { bag.steps.count }
    private var step: SewStep { bag.steps[min(max(at, 0), total - 1)] }
    private var last: Bool { at + 1 >= total }

    var body: some View {
        GeometryReader { g in
            let whole = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
            ZStack(alignment: .bottom) {
                Theme.tile.ignoresSafeArea()
                FilmView(stage: stage).ignoresSafeArea().opacity(shown ? 1 : 0)
                    .accessibilityElement().accessibilityLabel(loc("step.\(step.key).t")).accessibilityHint(loc("film.turn")).accessibilityAddTraits(.isImage)
                VStack(spacing: 0) {
                    HStack {
                        Text(loc("film.step", "\(at + 1)", "\(total)")).font(.subheadline.weight(.medium)).foregroundStyle(Theme.soft).contentTransition(.numericText())
                        Spacer()
                        Button { dismiss() } label: { RoundIcon(name: "xmark") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel(loc("ok.close"))
                    }
                    .padding(.leading, 22).padding(.trailing, 16).padding(.top, 4)
                    Spacer()
                    panel(g.size.height * 0.27)
                        .background { GeometryReader { p in Color.clear.onAppear { cover(p.size.height, g, whole) }.onChange(of: p.size.height) { _, h in cover(h, g, whole) } } }
                        .padding(.horizontal, 10).padding(.bottom, g.safeAreaInsets.bottom > 0 ? 0 : 10)
                        .frame(maxWidth: 640)
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            stage.ended = { withAnimation(Theme.snappy) { playing = false; ended = true } }
            load()
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; stage.pause() }
        .onChange(of: playing) { _, on in rest(on) }
    }

    // MARK: Words and controls

    private func panel(_ most: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(loc("step.\(step.key).t")).font(.display(24)).lineLimit(2).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
                AtMost(most: most) { ScrollView { words }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden) }
            }
            .id(at).transition(.opacity)
            Scrubber(stage: stage, awake: awake, held: $held) { on in
                if on { ended = false } else if playing { stage.play() }
            }
            HStack {
                Button { Haptic.tick(); slow.toggle(); stage.slow(slow) } label: {
                    Text(verbatim: "½×").font(.system(size: 17, weight: .medium)).foregroundStyle(slow ? .white : Theme.ink)
                        .frame(width: 44, height: 44).background(slow ? Theme.ink : Theme.tile, in: Circle())
                }
                .accessibilityLabel(loc("film.slow")).accessibilityAddTraits(slow ? .isSelected : [])
                Spacer()
                Button { go(-1) } label: { Image(systemName: "backward.end.fill").font(.system(size: 20)).frame(width: 52, height: 52).contentShape(Rectangle()) }
                    .disabled(at == 0).opacity(at == 0 ? 0.25 : 1).accessibilityLabel(loc("film.back"))
                Button { toggle() } label: {
                    Image(systemName: ended ? "arrow.counterclockwise" : (playing ? "pause.fill" : "play.fill")).font(.system(size: 25, weight: .semibold)).foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace)).frame(width: 68, height: 68).background(Theme.ink, in: Circle())
                }
                .padding(.horizontal, 12).accessibilityLabel(loc(ended ? "film.again" : (playing ? "film.pause" : "film.play")))
                Button { go(1) } label: {
                    Image(systemName: "forward.end.fill").font(.system(size: 20)).foregroundStyle(ended && !last ? Theme.thread : Theme.ink)
                        .frame(width: 52, height: 52).contentShape(Rectangle())
                }
                .disabled(last).opacity(last ? 0.25 : 1).accessibilityLabel(loc("film.next"))
                Spacer()
                let on = design.done.contains(step.key)
                Button {
                    Haptic.tap()
                    withAnimation(Theme.snappy) { if on { design.done.remove(step.key) } else { design.done.insert(step.key) } }
                } label: { DoneMark(on: on) }
                .accessibilityLabel(loc("ok.done")).accessibilityAddTraits(on ? .isSelected : [])
            }
            .buttonStyle(Press(scale: 0.9))
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14)
        .background(.white, in: .card)
        .shadow(color: Theme.ink.opacity(0.07), radius: 24, y: 6)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(voice.say("step.\(step.key).b", voice.args(step.args))).font(.callout).foregroundStyle(Theme.ink.opacity(0.82)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            if let t = Tip.text(step.key) { Tip(text: t) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Running it

    private func cover(_ h: CGFloat, _ g: GeometryProxy, _ whole: CGFloat) {
        guard whole > 0 else { return }
        stage.room(top: (g.safeAreaInsets.top + 44) / whole, bottom: (h + g.safeAreaInsets.bottom + 10) / whole)
    }

    private func toggle() {
        Haptic.tap()
        if ended {
            // back to the beginning behind a short blink, not with a jump
            ended = false
            withAnimation(.easeOut(duration: 0.18)) { shown = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { stage.play(); playing = true; withAnimation(.easeOut(duration: 0.3)) { shown = true } }
            return
        }
        playing.toggle()
        if playing { stage.play() } else { stage.pause() }
    }

    private func go(_ by: Int) {
        let n = at + by
        guard n >= 0, n < total else { return }
        Haptic.tap()
        if n >= open { unlock(); return }
        withAnimation(.easeInOut(duration: 0.3)) { at = n }
        load()
    }

    private func load() {
        asked += 1
        let ticket = asked, s = step, b = bag, d = design, start = Date()
        ended = false; playing = false; stage.pause()
        withAnimation(.easeOut(duration: 0.2)) { shown = false }
        DispatchQueue.global(qos: .userInitiated).async {
            guard let f = FilmMaker.film(s, b) else { return }
            let print = FilmStage.Print(f, d), wait = max(0, 0.22 + start.timeIntervalSinceNow)
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                guard ticket == asked else { return }
                var from = 0.0, run = !still
                #if DEBUG
                if Demo.scene == "film", UserDefaults.standard.object(forKey: "at") != nil { from = f.length * UserDefaults.standard.double(forKey: "at"); run = false }
                #endif
                stage.show(print, at: from)
                withAnimation(.easeOut(duration: 0.4)) { shown = true }
                guard run else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if ticket == asked, !ended { stage.play(); playing = true } }
            }
        }
    }

    /// The position line only keeps drawing while something moves.
    private func rest(_ on: Bool) {
        if on { awake = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { if !playing { awake = false } }
    }
}

final class FilmBox: ObservableObject { let stage = FilmStage() }

/// The line under a film. It thickens under the finger.
private struct Scrubber: View {
    var stage: FilmStage
    var awake: Bool
    @Binding var held: Bool
    var changed: (Bool) -> Void

    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: nil, paused: !awake && !held)) { _ in
                let n = stage.now, part: CGFloat = CGFloat(min(1, max(0, n.time / max(n.length, 0.1))))
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line)
                    Capsule().fill(Theme.ink).frame(width: max(held ? 9 : 5, g.size.width * part))
                }
                .frame(height: held ? 9 : 5)
                .frame(maxHeight: .infinity)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !held { Haptic.tick(); withAnimation(Theme.snappy) { held = true }; changed(true) }
                    stage.seek(stage.now.length * Double(min(1, max(0, v.location.x / max(g.size.width, 1)))))
                }
                .onEnded { _ in withAnimation(Theme.snappy) { held = false }; changed(false) })
        }
        .frame(height: 26)
        .accessibilityElement().accessibilityLabel(loc("film.position"))
        .accessibilityValue(Text(verbatim: "\(Int(stage.now.time / max(stage.now.length, 0.1) * 100)) %"))
        .accessibilityAdjustableAction { d in stage.seek(stage.now.time + (d == .increment ? 1 : -1)) }
    }
}

/// The film itself.
struct FilmView: UIViewRepresentable {
    var stage: FilmStage

    func makeCoordinator() -> Hands { Hands(stage) }
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero, options: nil)
        v.scene = stage.scene; v.pointOfView = stage.camera; v.delegate = stage
        v.backgroundColor = UIColor(Theme.tile)
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 120
        v.rendersContinuously = true
        v.isPlaying = true
        stage.view = v
        let h = context.coordinator
        let pan = UIPanGestureRecognizer(target: h, action: #selector(Hands.pan)); pan.maximumNumberOfTouches = 1
        let pinch = UIPinchGestureRecognizer(target: h, action: #selector(Hands.pinch))
        let twice = UITapGestureRecognizer(target: h, action: #selector(Hands.twice)); twice.numberOfTapsRequired = 2
        [pan, pinch, twice].forEach(v.addGestureRecognizer)
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {}

    final class Hands: NSObject {
        let stage: FilmStage
        init(_ s: FilmStage) { stage = s }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began: stage.grab()
            case .changed: let t = g.translation(in: g.view); g.setTranslation(.zero, in: g.view); stage.drag(Float(t.x), Float(t.y))
            default: let v = g.velocity(in: g.view); stage.release(Float(v.x), Float(v.y))
            }
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) { stage.pinch(Float(g.scale)); g.scale = 1 }
        @objc func twice() { stage.reset() }
    }
}

#if DEBUG
/// Every step of a bag at three moments, on one page. For checking.
struct FilmSheet: View {
    var design: Design
    @State private var shots: [Int: UIImage] = [:]
    var body: some View {
        GeometryReader { g in
            let bag = Drafter.build(design.spec), w = g.size.width / 3
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 0), count: 3), spacing: 0) {
                ForEach(0..<(bag.steps.count * 3), id: \.self) { i in
                    Color.gray.frame(width: w, height: w * 0.72).overlay { if let s = shots[i] { Image(uiImage: s).resizable() } }
                }
            }
            .task {
                let d = design
                DispatchQueue.global(qos: .userInitiated).async {
                    for (i, s) in bag.steps.enumerated() {
                        guard let f = FilmMaker.film(s, bag) else { continue }
                        let p = FilmStage.Print(f, d)
                        for (k, t) in [f.length * 0.35, f.poster, f.length * 0.98].enumerated() {
                            let img = FilmStage.still(p, at: t, size: CGSize(width: 440, height: 317))
                            DispatchQueue.main.async { shots[i * 3 + k] = img }
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}
#endif
