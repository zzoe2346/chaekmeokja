#if DEBUG
    import DesignSystem
    import SwiftUI
    import UIKit

    // 독서 마침 흐름 시제품(Debug 빌드만). 서버를 부르지 않고 넘겨받은 문장으로만 돈다.
    // 찾는 중 연출 → 문장마다 끌어올려 울림 + 감정 → (5단계면) 인생문장 순간 → 결산 한 장씩.
    // 시안: Claude Design 캔버스 "독서 마침 흐름 화려하게 — 시안"의 B안(끌어올리기로 바꿈), 소화 중, 인생문장, 결산
    // 시제품이라 DSMotion·DSColor 대신 곡선과 색을 직접 쓴다. 정식 화면으로 옮길 때 토큰으로 바꾼다.

    /// 시제품에 넘기는 문장 하나.
    struct ProtoSentence: Identifiable, Hashable {
        let id = UUID()
        let text: String
        let page: String
    }

    /// 시제품을 어디서부터 볼지.
    enum ProtoStart: String, CaseIterable, Identifiable {
        case whole = "처음부터 (찾는 중 → 울림 → 결산)"
        case feeling = "울림 고르기부터"
        case life = "인생문장 순간만"
        case wrap = "결산만"
        var id: String { rawValue }
    }

    /// 개발 도구가 시제품을 열 때 넘기는 것.
    struct FlowPrototypeRequest {
        let sentences: [ProtoSentence]
        let start: ProtoStart
        /// 연출 속도 배율. 1 보통, 클수록 느리다(영상 찍기용).
        let slowness: Double
        let haptics: Bool

        static let samples: [ProtoSentence] = [
            .init(text: "질문은 답보다 오래 남는다", page: "132쪽"),
            .init(text: "천천히 읽은 문장만 내 것이 된다", page: "147쪽"),
            .init(text: "작은 습관이 내일의 나를 만든다", page: "160쪽"),
            .init(text: "기록하지 않은 생각은 금방 흩어진다", page: "173쪽"),
            .init(text: "좋은 책은 읽는 사람을 조금씩 바꾼다", page: "188쪽"),
        ]

        /// 실행 인자 `-flowPrototype [feeling|life|wrap]`(없으면 처음부터), `-protoSlow`(느리게).
        static func fromArguments(_ arguments: [String]) -> FlowPrototypeRequest {
            var start = ProtoStart.whole
            if let index = arguments.firstIndex(of: "-flowPrototype"), index + 1 < arguments.count {
                switch arguments[index + 1] {
                case "feeling": start = .feeling
                case "life": start = .life
                case "wrap": start = .wrap
                default: break
                }
            }
            return FlowPrototypeRequest(
                sentences: Array(samples.prefix(3)), start: start,
                slowness: arguments.contains("-protoSlow") ? 1.8 : 1, haptics: true)
        }
    }

    // MARK: - 색, 햅틱

    private enum Proto {
        static func color(_ hex: UInt32, _ alpha: Double = 1) -> Color {
            Color(
                red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255, opacity: alpha)
        }
        static let night = color(0x0F1210)
        static let nightCard = color(0x1A1E1B)
        static let nightLine = color(0x2E332F)
        static let mint = color(0x6FBF95)
        static let green = color(0x2F6B4F)
        static let gold = color(0xE8D9A6)
        static let goldEdge = color(0xC9A24A)
        static let ink = color(0x17201B)
        static let paper = color(0xEDE6D6)
        static let muted = color(0xB3BAB4)

        static let levels: [(name: String, meaning: String)] = [
            ("스쳐 감", "읽고 지나감"), ("머묾", "잠깐 멈춰 다시 읽음"), ("스며듦", "생각이 조금 바뀜"),
            ("새겨짐", "오래 기억하고 싶음"), ("인생문장", "평생 가져갈 문장"),
        ]
        static let levelColors: [Color] = [
            color(0x9CC5AE), color(0x7DB396), color(0x4F8E6D), mint, gold,
        ]
        static let emotions = ["위로", "깨달음", "공감", "설렘", "감탄", "반성", "의문", "결심"]

        static func serif(_ size: CGFloat) -> Font { DSFont.serif(.semibold, size: size, relativeTo: .title) }
    }

    @MainActor
    private enum ProtoHaptics {
        static var enabled = true

        static func level(_ level: Int) {
            guard enabled else { return }
            let style: UIImpactFeedbackGenerator.FeedbackStyle = level >= 4 ? .heavy : (level >= 2 ? .medium : .light)
            UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: min(1, 0.45 + Double(level) * 0.11))
        }

        static func select() {
            guard enabled else { return }
            UISelectionFeedbackGenerator().selectionChanged()
        }

        static func soft() {
            guard enabled else { return }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }

        static func success() {
            guard enabled else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }

        /// 인생문장 순간. 묵직하게 한 번, 이어서 잦아드는 떨림.
        static func burst() async {
            guard enabled else { return }
            let heavy = UIImpactFeedbackGenerator(style: .heavy)
            heavy.prepare()
            heavy.impactOccurred(intensity: 1)
            for step in 0..<7 {
                try? await Task.sleep(for: .milliseconds(55))
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: max(0.2, 0.9 - Double(step) * 0.11))
            }
        }
    }

    // MARK: - 흐름

    struct FlowPrototypeView: View {
        let request: FlowPrototypeRequest
        let onClose: () -> Void

        private enum Step: Equatable {
            case digest
            case feeling(Int)
            case wrap
        }

        @State private var step: Step
        @State private var results: [Int: ProtoResult]
        @State private var lifeIndex: Int?

        init(request: FlowPrototypeRequest, onClose: @escaping () -> Void) {
            self.request = request
            self.onClose = onClose
            var results: [Int: ProtoResult] = [:]
            switch request.start {
            case .whole:
                _step = State(initialValue: .digest)
                _lifeIndex = State(initialValue: nil)
            case .feeling:
                _step = State(initialValue: .feeling(0))
                _lifeIndex = State(initialValue: nil)
            case .life:
                results[0] = ProtoResult(level: 5, emotions: [])
                _step = State(initialValue: .feeling(0))
                _lifeIndex = State(initialValue: 0)
            case .wrap:
                let sample = [2, 3, 5, 1, 4]
                for index in request.sentences.indices {
                    results[index] = ProtoResult(
                        level: sample[index % sample.count], emotions: [Proto.emotions[index % Proto.emotions.count]])
                }
                _step = State(initialValue: .wrap)
                _lifeIndex = State(initialValue: nil)
            }
            _results = State(initialValue: results)
            ProtoHaptics.enabled = request.haptics
        }

        var body: some View {
            ZStack {
                switch step {
                case .digest:
                    DigestStage(sentences: request.sentences, slowness: request.slowness) {
                        go(.feeling(0))
                    }
                    .transition(.opacity)
                case .feeling(let index):
                    HoldFeelingStage(
                        sentence: request.sentences[index], index: index, total: request.sentences.count,
                        initial: results[index], slowness: request.slowness,
                        onLife: { withAnimation(.easeInOut(duration: 0.25)) { lifeIndex = index } },
                        onNext: { result in
                            results[index] = result
                            go(index + 1 < request.sentences.count ? .feeling(index + 1) : .wrap)
                        }
                    )
                    .id(index)
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
                case .wrap:
                    WrapStage(
                        sentences: request.sentences, results: results, slowness: request.slowness, onFinish: onClose
                    )
                    .transition(.opacity)
                }

                if let index = lifeIndex {
                    LifeMomentStage(sentence: request.sentences[index], slowness: request.slowness) {
                        withAnimation(.easeInOut(duration: 0.3)) { lifeIndex = nil }
                    }
                    .transition(.opacity)
                    .zIndex(2)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.12), in: .circle)
                }
                .accessibilityLabel("시제품 닫기")
                .padding(.trailing, 16)
                .padding(.top, 4)
            }
            .preferredColorScheme(.dark)
        }

        private func go(_ next: Step) {
            withAnimation(.spring(duration: 0.55, bounce: 0.12)) { step = next }
        }
    }

    struct ProtoResult: Equatable {
        var level: Int
        var emotions: [String]
    }

    // MARK: - 찾는 중

    /// 사진 위로 빛 띠가 훑고, 표시한 줄이 빛나고, 문장 카드가 떠오른다. 문장마다 한 번.
    private struct DigestStage: View {
        let sentences: [ProtoSentence]
        let slowness: Double
        let onDone: () -> Void

        @State private var scan: CGFloat = 0
        @State private var scanning = false
        @State private var marked = false
        @State private var lifted = false
        @State private var found = 0
        @State private var current = 0
        @State private var dots = false

        var body: some View {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Text("표시한 문장을 찾고 있어요")
                        .font(.system(size: 22, weight: .heavy))
                    HStack(spacing: 6) {
                        ForEach(0..<3) { index in
                            Circle().fill(Proto.mint).frame(width: 6, height: 6)
                                .offset(y: dots ? -5 : 0)
                                .animation(
                                    .easeInOut(duration: 0.5).repeatForever().delay(Double(index) * 0.15), value: dots)
                        }
                    }
                    Text("사진 \(sentences.count)장 중 \(min(current + 1, sentences.count))번째")
                        .font(.system(size: 14))
                        .foregroundStyle(Proto.muted)
                        .contentTransition(.numericText())
                }
                .padding(.top, 56)

                ZStack(alignment: .top) {
                    page
                        .rotation3DEffect(.degrees(lifted ? 20 : 0), axis: (1, 0, 0), perspective: 0.6)
                        .scaleEffect(lifted ? 0.86 : 1)
                        .offset(y: lifted ? 70 : 0)
                        .opacity(lifted ? 0.45 : 1)

                    if lifted, current < sentences.count {
                        foundCard(sentences[current])
                            .transition(
                                .asymmetric(
                                    insertion: .offset(y: 220).combined(with: .scale(scale: 0.7)).combined(
                                        with: .opacity),
                                    removal: .offset(y: -40).combined(with: .opacity)))
                    }
                }
                .frame(maxHeight: .infinity)

                Text("문장 \(found)개를 찾았어요")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Proto.gold)
                    .contentTransition(.numericText())
                    .opacity(found > 0 ? 1 : 0)

                Button("건너뛰기", action: onDone)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Proto.muted)
                    .frame(height: 44)
                    .padding(.bottom, 12)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Proto.night)
            .foregroundStyle(.white)
            .task { await run() }
        }

        private var page: some View {
            let widths: [CGFloat] = [0.92, 1, 0.86, 0.96, 0.7, 1, 0.78, 0.94, 0.88, 0.99, 0.64, 0.9, 0.82]
            return VStack(alignment: .leading, spacing: 13) {
                ForEach(widths.indices, id: \.self) { index in
                    let isMark = index == 5 || index == 6
                    GeometryReader { proxy in
                        Capsule()
                            .fill(isMark ? Proto.color(0x5B533F) : Proto.color(0xB9B09C))
                            .frame(width: proxy.size.width * widths[index])
                    }
                    .frame(height: 7)
                    .padding(.vertical, isMark ? 3 : 0)
                    .background(
                        isMark && marked ? Proto.gold.opacity(0.85) : .clear, in: .rect(cornerRadius: 4)
                    )
                    .shadow(color: isMark && marked ? Proto.gold.opacity(0.9) : .clear, radius: 12)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(width: 280, height: 400, alignment: .top)
            .background(Proto.paper, in: .rect(cornerRadius: 10))
            .overlay(alignment: .top) {
                GeometryReader { proxy in
                    LinearGradient(
                        colors: [Proto.mint.opacity(0), Proto.mint.opacity(0.5), Proto.mint.opacity(0)],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: 60)
                    .overlay(alignment: .bottom) { Rectangle().fill(Proto.mint).frame(height: 2) }
                    .offset(y: scan * proxy.size.height - 30)
                    .opacity(scanning ? 1 : 0)
                }
            }
            .clipShape(.rect(cornerRadius: 10))
            .shadow(color: .black.opacity(0.5), radius: 30, y: 20)
        }

        private func foundCard(_ sentence: ProtoSentence) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("찾은 문장").font(.system(size: 12, weight: .bold)).foregroundStyle(Proto.green)
                Text("“\(sentence.text)”").font(Proto.serif(22)).foregroundStyle(Proto.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sentence.page).font(.system(size: 12)).foregroundStyle(Proto.color(0x4F5650))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Proto.gold.opacity(0.6), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 25, y: 18)
            .padding(.top, 20)
        }

        private func wait(_ seconds: Double) async {
            try? await Task.sleep(for: .seconds(seconds * slowness))
        }

        private func run() async {
            dots = true
            for index in sentences.indices {
                if Task.isCancelled { return }
                current = index
                scan = 0
                scanning = true
                withAnimation(.easeInOut(duration: 1.1 * slowness)) { scan = 1 }
                await wait(0.75)
                withAnimation(.easeOut(duration: 0.3)) { marked = true }
                ProtoHaptics.soft()
                await wait(0.5)
                scanning = false
                withAnimation(.spring(duration: 0.6, bounce: 0.3)) {
                    lifted = true
                    found = index + 1
                }
                ProtoHaptics.level(3)
                await wait(1.3)
                withAnimation(.spring(duration: 0.45, bounce: 0.1)) {
                    lifted = false
                    marked = false
                }
                await wait(0.35)
            }
            if Task.isCancelled { return }
            ProtoHaptics.success()
            onDone()
        }
    }

    // MARK: - 끌어올려 울림

    /// 오른쪽 빛 기둥을 엄지로 위로 끌어올린다. 손가락 높이가 곧 울림 단계이고, 내리면 줄어든다.
    /// 손을 떼면 그 단계로 정하고 감정 칩이 튀어나온다. 맨 위(인생문장)에서 떼면 인생문장 순간으로 이어진다.
    private struct HoldFeelingStage: View {
        let sentence: ProtoSentence
        let index: Int
        let total: Int
        let initial: ProtoResult?
        let slowness: Double
        let onLife: () -> Void
        let onNext: (ProtoResult) -> Void

        @State private var progress: Double = 0
        @State private var level = 0
        @State private var dragging = false
        @State private var released = false
        @State private var emotions: [String] = []
        @State private var nudge = false

        /// 빛 기둥 높이. 감정 칩이 나오면 조금 줄어든다.
        private var trackHeight: CGFloat { released ? 250 : 330 }
        private let trackWidth: CGFloat = 92
        private var isLife: Bool { level == 5 }
        private var tint: Color { isLife ? Proto.gold : Proto.mint }

        var body: some View {
            VStack(spacing: 18) {
                HStack {
                    Text("읽고 있는 책 · \(sentence.page)")
                    Spacer()
                    Text("\(index + 1) / \(total)")
                        .padding(.trailing, 56)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Proto.muted)
                .padding(.top, 14)

                Text(sentenceText)
                    .font(Proto.serif(29))
                    .lineSpacing(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 20)
                    .contentTransition(.interpolate)

                Spacer(minLength: 8)

                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(level == 0 ? "끌어올려 보세요" : Proto.levels[level - 1].name)
                            .font(.system(size: level == 0 ? 28 : 42, weight: .black))
                            .foregroundStyle(isLife ? Proto.gold : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .id(level)
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.6, anchor: .leading).combined(with: .opacity)
                                        .combined(with: .offset(y: 12)),
                                    removal: .opacity))
                        Text(level == 0 ? "얼마나 울렸는지 손으로 채워요" : Proto.levels[level - 1].meaning)
                            .font(.system(size: 15))
                            .foregroundStyle(Proto.muted)
                        if released {
                            chips
                                .padding(.top, 14)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    track
                }

                bottom
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // 빛은 화면보다 커서 배경에 둔다. 앞에 두면 화면 폭을 넓혀 글이 옆으로 밀린다.
            .background { background }
            .foregroundStyle(.white)
            .onAppear {
                if let initial {
                    level = initial.level
                    progress = Double(initial.level) / 5
                    emotions = initial.emotions
                    released = true
                }
                nudge = true
            }
        }

        // 아래에서 차오르는 빛. 끌어올린 만큼 커지고 밝아진다. 바탕은 천천히 흐르는 메시 그라디언트.
        private var background: some View {
            ZStack {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let wobble = Float(sin(t * 0.6)) * 0.06
                    MeshGradient(
                        width: 3, height: 3,
                        points: [
                            [0, 0], [0.5, 0], [1, 0],
                            [0, 0.5], [0.5 + wobble, 0.55 - wobble], [1, 0.5],
                            [0, 1], [0.5 - wobble, 1], [1, 1],
                        ],
                        colors: [
                            Proto.night, Proto.night, Proto.night,
                            Proto.color(0x121815), Proto.color(0x14201A), Proto.color(0x121815),
                            Proto.color(0x13241B), Proto.color(0x183326), Proto.color(0x13241B),
                        ]
                    )
                }
                RadialGradient(colors: [tint, .clear], center: .center, startRadius: 0, endRadius: 260)
                    .frame(width: 560, height: 560)
                    .scaleEffect(0.35 + progress * 1.35)
                    .opacity(level == 0 ? 0 : 0.25 + progress * 0.5)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .offset(y: 280)
            }
            .ignoresSafeArea()
        }

        private var sentenceText: AttributedString {
            let words = "“\(sentence.text)”".split(separator: " ").map(String.init)
            let lit = Int((Double(words.count) * progress).rounded(.up))
            var result = AttributedString()
            for (offset, word) in words.enumerated() {
                var part = AttributedString(word + (offset == words.count - 1 ? "" : " "))
                part.foregroundColor = offset < lit ? (isLife ? Proto.color(0xFFF6DA) : .white) : Proto.color(0x5A615C)
                result += part
            }
            return result
        }

        private var chips: some View {
            DSFlowLayout(spacing: 8) {
                ForEach(Array(Proto.emotions.enumerated()), id: \.element) { offset, emotion in
                    let on = emotions.contains(emotion)
                    Button {
                        ProtoHaptics.select()
                        withAnimation(.spring(duration: 0.3, bounce: 0.5)) {
                            if on { emotions.removeAll { $0 == emotion } } else { emotions.append(emotion) }
                        }
                    } label: {
                        Text(emotion)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(on ? Proto.night : .white)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(on ? tint : Proto.nightCard.opacity(0.85), in: .capsule)
                            .overlay(Capsule().stroke(on ? .clear : Proto.nightLine, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(on ? 1.08 : 1)
                    .modifier(PopIn(delay: Double(offset) * 0.045))
                }
            }
            .transition(.opacity)
        }

        // 빛 기둥. 다섯 칸 눈금, 손가락 높이까지 차오르는 빛, 맨 위의 손잡이.
        private var track: some View {
            let fill = max(0, progress) * trackHeight
            return ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 28)
                    .fill(Proto.nightCard.opacity(0.9))
                    .overlay(RoundedRectangle(cornerRadius: 28).stroke(Proto.nightLine, lineWidth: 1.5))

                RoundedRectangle(cornerRadius: 28)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.55), tint], startPoint: .bottom, endPoint: .top)
                    )
                    .frame(height: fill)
                    .shadow(color: tint.opacity(level == 0 ? 0 : 0.6), radius: dragging ? 22 : 12)

                // 칸 사이 눈금. 지난 칸은 진하게.
                VStack(spacing: 0) {
                    ForEach((1...4).reversed(), id: \.self) { step in
                        Spacer()
                        Capsule()
                            .fill(step < level ? Proto.night.opacity(0.35) : Proto.nightLine)
                            .frame(width: 26, height: 3)
                    }
                    Spacer()
                }
                .frame(height: trackHeight)
                .allowsHitTesting(false)

                // 손잡이. 고르기 전에는 위로 살짝 들썩이며 끌어올리라고 알린다.
                Capsule()
                    .fill(.white)
                    .frame(width: trackWidth - 20, height: 30)
                    .overlay {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(Proto.night)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                    .scaleEffect(dragging ? 1.12 : 1)
                    .offset(y: -max(6, fill - 34) - (level == 0 && nudge ? 10 : 0))
                    .animation(
                        level == 0 ? .easeInOut(duration: 0.8).repeatForever() : .default, value: nudge)
            }
            .frame(width: trackWidth, height: trackHeight)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in move(to: value.location.y) }
                    .onEnded { _ in release() }
            )
            .accessibilityElement()
            .accessibilityLabel("울림")
            .accessibilityValue(level == 0 ? "안 고름" : Proto.levels[level - 1].name)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(level: min(5, level + 1))
                case .decrement: set(level: max(1, level - 1))
                @unknown default: break
                }
            }
        }

        @ViewBuilder
        private var bottom: some View {
            if released {
                Button {
                    ProtoHaptics.soft()
                    onNext(ProtoResult(level: level, emotions: emotions))
                } label: {
                    Text(index + 1 < total ? "다음 문장" : "이번 독서 보기")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Proto.night)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(isLife ? Proto.gold : .white, in: .capsule)
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("빛 기둥을 위로 끌어올림 · 손을 떼면 저장")
                    .font(.system(size: 13))
                    .foregroundStyle(Proto.muted)
                    .frame(height: 54)
            }
        }

        /// 손가락 높이를 울림으로 바꾼다. 맨 아래도 1단계.
        private func move(to y: CGFloat) {
            if !dragging {
                withAnimation(.spring(duration: 0.25, bounce: 0.3)) { dragging = true }
            }
            let next = min(1, max(0.06, 1 - y / trackHeight))
            progress = next
            let nextLevel = min(5, max(1, Int((next * 5).rounded(.up))))
            if nextLevel != level {
                withAnimation(.spring(duration: 0.35, bounce: 0.45)) { level = nextLevel }
                ProtoHaptics.level(nextLevel)
            }
        }

        private func release() {
            guard dragging else { return }
            set(level: max(1, level))
            if level == 5 {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(200))
                    onLife()
                }
            } else {
                ProtoHaptics.success()
            }
        }

        /// 단계 칸에 맞춰 빛을 맞추고 감정 칩을 띄운다.
        private func set(level chosen: Int) {
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) {
                dragging = false
                level = chosen
                progress = Double(chosen) / 5
                released = true
            }
        }
    }

    /// 나타날 때 아래에서 튀어 오른다. `delay`만큼 늦게.
    private struct PopIn: ViewModifier {
        let delay: Double
        @State private var shown = false

        func body(content: Content) -> some View {
            content
                .offset(y: shown ? 0 : 26)
                .scaleEffect(shown ? 1 : 0.6)
                .opacity(shown ? 1 : 0)
                .onAppear {
                    withAnimation(.spring(duration: 0.45, bounce: 0.5).delay(delay)) { shown = true }
                }
        }
    }

    // MARK: - 인생문장 순간

    /// 바탕이 어두워지고 카드가 뒤집혀 검정·금색 카드가 되며 조각이 터진다.
    private struct LifeMomentStage: View {
        let sentence: ProtoSentence
        let slowness: Double
        let onDone: () -> Void

        @State private var dark = false
        @State private var flipped = false
        @State private var burst = false
        @State private var titleShown = false
        @State private var shine = false

        private struct Piece: Identifiable {
            let id: Int
            let dx: CGFloat
            let dy: CGFloat
            let spin: Double
            let color: Color
            let size: CGSize
        }

        private let pieces: [Piece] = (0..<22).map { index in
            let angle = Double(index) / 22 * .pi * 2 + Double.random(in: -0.2...0.2)
            let distance = CGFloat.random(in: 170...300)
            let colors = [Proto.gold, Proto.mint, .white, Proto.goldEdge]
            return Piece(
                id: index, dx: cos(angle) * distance, dy: sin(angle) * distance,
                spin: Double.random(in: -320...320), color: colors[index % colors.count],
                size: CGSize(width: CGFloat.random(in: 7...12), height: CGFloat.random(in: 10...16)))
        }

        var body: some View {
            ZStack {
                (dark ? Color.black : Proto.night).opacity(dark ? 0.96 : 0.6).ignoresSafeArea()

                VStack(spacing: 26) {
                    VStack(spacing: 6) {
                        Text("평생 가져갈 문장")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Proto.muted)
                        Text("인생문장")
                            .font(.system(size: 46, weight: .black))
                            .foregroundStyle(Proto.gold)
                    }
                    .scaleEffect(titleShown ? 1 : 0.6)
                    .opacity(titleShown ? 1 : 0)
                    .padding(.top, 70)

                    ZStack {
                        ForEach(pieces) { piece in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(piece.color)
                                .frame(width: piece.size.width, height: piece.size.height)
                                .rotationEffect(.degrees(burst ? piece.spin : 0))
                                .offset(x: burst ? piece.dx : 0, y: burst ? piece.dy : 0)
                                .opacity(burst ? 0 : 1)
                        }
                        card
                    }
                    .frame(height: 320)

                    Spacer()

                    VStack(spacing: 12) {
                        Text("이 문장은 카드로 간직돼요")
                            .font(.system(size: 14))
                            .foregroundStyle(Proto.muted)
                        Button {
                            ProtoHaptics.soft()
                            onDone()
                        } label: {
                            Text("감정 고르기")
                                .font(.system(size: 17, weight: .heavy))
                                .foregroundStyle(Proto.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(Proto.gold, in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                    .opacity(titleShown ? 1 : 0)
                    .padding(.bottom, 12)
                }
                .padding(.horizontal, 24)
            }
            .foregroundStyle(.white)
            .task { await play() }
        }

        private var card: some View {
            ZStack {
                // 앞면: 고르기 전 흰 카드.
                VStack(alignment: .leading, spacing: 14) {
                    Text("읽고 있는 책 · \(sentence.page)").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Proto.color(0x4F5650))
                    Text("“\(sentence.text)”").font(Proto.serif(26)).foregroundStyle(Proto.ink)
                    Spacer()
                    Text("새겨짐").font(.system(size: 17, weight: .bold)).foregroundStyle(Proto.green)
                }
                .padding(26)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.white, in: .rect(cornerRadius: 24))
                .opacity(flipped ? 0 : 1)

                // 뒷면: 검정·금색 카드. 뒤집혀 보이므로 미리 180도 돌려 둔다.
                VStack(alignment: .leading, spacing: 14) {
                    Text("읽고 있는 책 · \(sentence.page)").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Proto.gold)
                    Text("“\(sentence.text)”").font(Proto.serif(26)).foregroundStyle(.white)
                    Spacer()
                    HStack(alignment: .bottom) {
                        Text(Date.now, format: .dateTime.year().month().day())
                            .font(.system(size: 13)).foregroundStyle(Proto.muted)
                        Spacer()
                        Text("인생\n문장" + ".")
                            .font(.system(size: 15, weight: .black))
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(26)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Proto.ink, in: .rect(cornerRadius: 24))
                .overlay {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [.clear, Proto.gold.opacity(0.35), .clear], startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: proxy.size.width * 0.5)
                        .rotationEffect(.degrees(20))
                        .offset(x: shine ? proxy.size.width * 1.3 : -proxy.size.width * 0.8)
                    }
                    .clipShape(.rect(cornerRadius: 24))
                    .allowsHitTesting(false)
                }
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Proto.goldEdge, lineWidth: 2))
                .rotation3DEffect(.degrees(180), axis: (0, 1, 0))
                .opacity(flipped ? 1 : 0)
            }
            .shadow(color: (flipped ? Color.black : .clear).opacity(0.6), radius: 35, y: 25)
            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (0, 1, 0), perspective: 0.5)
            .scaleEffect(flipped ? 1 : 0.96)
        }

        private func play() async {
            withAnimation(.easeInOut(duration: 0.4 * slowness)) { dark = true }
            try? await Task.sleep(for: .seconds(0.35 * slowness))
            withAnimation(.spring(duration: 0.8 * slowness, bounce: 0.25)) { flipped = true }
            try? await Task.sleep(for: .seconds(0.38 * slowness))
            withAnimation(.easeOut(duration: 1.2 * slowness)) { burst = true }
            await ProtoHaptics.burst()
            withAnimation(.spring(duration: 0.6, bounce: 0.45)) { titleShown = true }
            withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { shine = true }
        }
    }

    // MARK: - 결산

    /// 한 장에 하나씩 크게. 위로 넘기면 다음 장.
    private struct WrapStage: View {
        let sentences: [ProtoSentence]
        let results: [Int: ProtoResult]
        let slowness: Double
        let onFinish: () -> Void

        @State private var current: Int? = 0
        @State private var minutes = 0
        @State private var grown = false
        @State private var hintUp = false
        private let pageCount = 4

        private var page: Int { current ?? 0 }
        private var backgrounds: [Color] { [Proto.green, Proto.ink, .black, Proto.gold] }
        private func ink(_ index: Int) -> Color { index == 3 ? Proto.ink : .white }
        private var ink: Color { ink(page) }

        var body: some View {
            // 한 장씩 딱 맞춰 멈추는 세로 넘김. 장마다 제 바탕색이 있어 넘기는 동안 색이 함께 밀려 올라온다.
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        pageContent(index)
                            .foregroundStyle(ink(index))
                            .padding(.horizontal, 24)
                            .padding(.top, 60)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(backgrounds[index])
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            .ignoresSafeArea()
            // 상태 표시줄 칸도 지금 장의 색으로 칠한다.
            .background(backgrounds[page].ignoresSafeArea())
            .overlay(alignment: .top) {
                HStack(spacing: 4) {
                    ForEach(0..<pageCount, id: \.self) { index in
                        Capsule()
                            .fill(index <= page ? ink : ink.opacity(0.25))
                            .frame(height: 3)
                    }
                }
                .padding(.top, 8)
                .padding(.leading, 24)
                .padding(.trailing, 80)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 14) {
                    if page < pageCount - 1 {
                        VStack(spacing: 2) {
                            Image(systemName: "chevron.up").font(.system(size: 14, weight: .heavy))
                            Text("위로 넘겨 다음 장").font(.system(size: 13))
                        }
                        .foregroundStyle(ink.opacity(0.75))
                        .offset(y: hintUp ? -6 : 0)
                        .animation(.easeInOut(duration: 0.7).repeatForever(), value: hintUp)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    }
                    Button {
                        ProtoHaptics.success()
                        onFinish()
                    } label: {
                        Text("마치기")
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundStyle(backgrounds[page])
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(ink, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .animation(.easeInOut(duration: 0.3), value: page)
            }
            .onAppear { hintUp = true }
            .onChange(of: page) {
                ProtoHaptics.select()
                grown = false
            }
            .task(id: page) { await enter() }
        }

        @ViewBuilder
        private func pageContent(_ index: Int) -> some View {
            switch index {
            case 0: minutesPage
            case 1: levelsPage
            case 2: bestPage
            default: actionPage
            }
        }

        private var minutesPage: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("이번 독서 시간").font(.system(size: 20, weight: .bold))
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text("\(minutes)")
                        .font(.system(size: 120, weight: .black))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(minutes)))
                    Text("분").font(.system(size: 40, weight: .black))
                }
                Text("문장 \(sentences.count)개를 남겼어요")
                    .font(.system(size: 17))
                    .opacity(0.85)
                    .padding(.top, 14)
            }
            .padding(.top, 70)
        }

        private var levelsPage: some View {
            let counts = (1...5).map { level in results.values.filter { $0.level == level }.count }
            let top = max(1, counts.max() ?? 1)
            return VStack(alignment: .leading, spacing: 18) {
                Text("남긴 문장 \(sentences.count)개의 울림").font(.system(size: 20, weight: .bold))
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(0..<5, id: \.self) { index in
                        VStack(spacing: 8) {
                            Text("\(counts[index])").font(.system(size: 20, weight: .black))
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Proto.levelColors[index])
                                .frame(height: grown ? 24 + CGFloat(counts[index]) / CGFloat(top) * 200 : 0)
                            Text(Proto.levels[index].name)
                                .font(.system(size: 12, weight: .bold))
                                .opacity(0.85)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 300, alignment: .bottom)
            }
            .padding(.top, 50)
        }

        private var best: (sentence: ProtoSentence, result: ProtoResult)? {
            let ranked = results.sorted { $0.value.level > $1.value.level }
            guard let first = ranked.first, first.key < sentences.count else { return nil }
            return (sentences[first.key], first.value)
        }

        private var bestPage: some View {
            VStack(alignment: .leading, spacing: 18) {
                Text(best?.result.level == 5 ? "이번 독서의 인생문장" : "가장 크게 울린 문장")
                    .font(.system(size: 20, weight: .bold))
                if let best {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("“\(best.sentence.text)”").font(Proto.serif(27)).foregroundStyle(.white)
                        Text(
                            ([best.sentence.page, Proto.levels[best.result.level - 1].name] + best.result.emotions)
                                .joined(separator: " · ")
                        )
                        .font(.system(size: 13))
                        .foregroundStyle(Proto.gold)
                    }
                    .padding(26)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Proto.ink, in: .rect(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).stroke(Proto.goldEdge, lineWidth: 2))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 20)
                    .scaleEffect(grown ? 1 : 0.5)
                    .opacity(grown ? 1 : 0)
                }
            }
            .padding(.top, 50)
        }

        private var actionPage: some View {
            VStack(alignment: .leading, spacing: 14) {
                Text("문장에서 꺼낸 해보기").font(.system(size: 20, weight: .bold))
                Text("내일 대화에서 답보다 질문 하나를 먼저 꺼내기")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Proto.ink)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: .rect(cornerRadius: 20))
                    .offset(y: grown ? 0 : 30)
                    .opacity(grown ? 1 : 0)
                Text("해보면 해본 것으로 옮겨져요").font(.system(size: 15)).opacity(0.9)
            }
            .padding(.top, 50)
        }

        private func enter() async {
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.spring(duration: 0.8 * slowness, bounce: 0.35)) { grown = true }
            guard page == 0 else {
                ProtoHaptics.level(page == 2 ? 5 : 2)
                return
            }
            minutes = 0
            let target = 47
            for value in stride(from: 0, through: target, by: 1) {
                if Task.isCancelled { return }
                withAnimation(.snappy(duration: 0.1)) { minutes = value }
                if value % 6 == 0 { ProtoHaptics.select() }
                try? await Task.sleep(for: .milliseconds(Int(22 * slowness)))
            }
            ProtoHaptics.level(4)
        }
    }
#endif
