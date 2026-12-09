import DesignSystem
import SwiftUI

/// 문장 탭 한 장씩 보기의 한 장. 책 색 바탕에 큰 본명조 문장, 아래에 한 줄 감상과 책, 오른쪽에 하트·감상·공유.
///
/// 하트(좋아요)는 울림과 따로, 몇 번이든 누른다. 기기에만 남긴다(`SentenceLikes`).
/// - 두 번 탭: 누른 자리에서 하트가 튀고, 가운데에 큰 하트와 수가 잠깐 뜬다.
/// - 하트 버튼을 길게 누르기: 가운데 하트가 부풀며 수가 점점 빨리 오르고, 놓으면 펑 터진다.
/// - 진동은 심장 박동처럼 두 번 두근(`HeartHaptics`). 문장 글자는 움직이지 않는다.
struct SentencePage: View {
    let row: MySentencesModel.Row
    let likes: SentenceLikes
    /// 장 위에 뜨는 한 줄과 상태 표시줄 높이. 장은 화면 위 끝부터 그리고 글은 이 아래부터 놓는다.
    let topInset: CGFloat
    /// 아래 탭 바 높이. 책 줄과 버튼 줄은 이 위에 놓는다.
    let bottomInset: CGFloat
    let onOpen: () -> Void
    let onFeeling: () -> Void

    /// 떠오르는 작은 하트. `origin`이 nil이면 하트 버튼에서, 있으면 그 자리에서 튄다.
    @State private var bursts: [Burst] = []
    /// 가운데 큰 하트와 수를 보이는 중.
    @State private var bigHeart = false
    /// 이번 연타(또는 길게 누르기)에서 더한 수. 클수록 진동이 세고 가운데 하트가 크다.
    @State private var combo = 0
    @State private var lastLikeAt = Date.distantPast
    @State private var hideToken = UUID()
    /// 길게 누르는 중의 부푼 정도(1부터).
    @State private var swell: CGFloat = 1
    @State private var isSwelling = false
    @State private var swellTask: Task<Void, Never>?

    struct Burst: Identifiable {
        let id = UUID()
        let origin: CGPoint?
        let dx: CGFloat
        let dy: CGFloat
    }

    private var ink: Color { BookCoverPalette.heroInk(at: row.paletteIndex) }
    private var inkSecondary: Color { BookCoverPalette.heroInkSecondary(at: row.paletteIndex) }
    private var count: Int { likes.count(row.id) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                content
                actions
                    .padding(.trailing, DSSpacing.s3)
                    // 아래 책 줄 위에 선다.
                    .padding(.bottom, bottomInset + DSSpacing.s8 * 2 + DSSpacing.s6)
                centerHeart
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                ForEach(bursts.filter { $0.origin != nil }) { burst in
                    FloatingHeart(dx: burst.dx, dy: burst.dy, size: 26)
                        .position(burst.origin ?? .zero)
                }
                .allowsHitTesting(false)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(BookCoverPalette.heroTint(at: row.paletteIndex))
            .contentShape(.rect)
            .onTapGesture(count: 2, coordinateSpace: .local) { location in
                like(at: location)
            }
            .onTapGesture(count: 1) { onOpen() }
        }
        .onDisappear { endSwell(cancelled: true) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: topInset)
            Image(systemName: "quote.opening")
                .imageScale(.large)
                .foregroundStyle(inkSecondary)
                .padding(.bottom, DSSpacing.s4)
                .accessibilityHidden(true)
            Text(row.text)
                .pageSentenceStyle(length: row.text.count)
                .foregroundStyle(ink)
                .multilineTextAlignment(.leading)
                // 크기를 골라도 넘치면 80%까지 줄인다.
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let feeling = row.feeling {
                FeelingLine(feeling)
                    .padding(.top, DSSpacing.s4)
            }
            if let note = row.feelingNote {
                noteView(note)
            }
            Spacer(minLength: DSSpacing.s4)
            HStack(alignment: .center, spacing: DSSpacing.s3) {
                if let title = row.bookTitle {
                    BookCover(.s, title: title, paletteIndex: row.paletteIndex, imageURL: row.coverURL)
                }
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    if let title = row.bookTitle {
                        Text(title)
                            .dsTextStyle(.body)
                            .foregroundStyle(ink)
                            .lineLimit(1)
                    }
                    Text(row.pageMetaText)
                        .dsTextStyle(.meta)
                        .foregroundStyle(inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.trailing, DSSpacing.tapMin + DSSpacing.s5)
            .padding(.bottom, bottomInset + DSSpacing.s6)
        }
        .padding(.leading, DSSpacing.s6)
        // 오른쪽 버튼 줄 자리.
        .padding(.trailing, DSSpacing.tapMin + DSSpacing.s5)
    }

    /// 내 한 줄 감상. 짧은 줄 아래 흐린 본명조, 움직임 없이 보인다. 길면 세 줄에서 줄인다. 누르면 감상 시트.
    private func noteView(_ note: String) -> some View {
        Button(action: onFeeling) {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                Rectangle()
                    .fill(inkSecondary.opacity(0.5))
                    .frame(width: 28, height: 1)
                Text(note)
                    .sentenceStyle(.sentenceMuted)
                    .foregroundStyle(inkSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, DSSpacing.s5)
    }

    /// 가운데 큰 하트와 지금 수.
    private var centerHeart: some View {
        VStack(spacing: DSSpacing.s2) {
            Image(systemName: "heart.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .foregroundStyle(DSColor.heart)
                .scaleEffect(bigHeart ? (isSwelling ? swell : 1 + min(CGFloat(combo), 20) * 0.03) : 0.4)
            Text(count, format: .number)
                .sentenceStyle(.quoteHero)
                .foregroundStyle(DSColor.heart)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(count)))
        }
        .opacity(bigHeart ? 0.95 : 0)
        .accessibilityHidden(true)
    }

    private var actions: some View {
        VStack(spacing: DSSpacing.s5) {
            ZStack {
                ForEach(bursts.filter { $0.origin == nil }) { burst in
                    FloatingHeart(dx: burst.dx, dy: burst.dy, size: 18)
                }
                actionLabel(
                    count > 0 ? "heart.fill" : "heart",
                    text: count > 0 ? count.formatted() : String(localized: .mySentencesPageLike),
                    tint: count > 0 ? DSColor.heart : ink
                )
                .contentTransition(.numericText(value: Double(count)))
                .scaleEffect(isSwelling ? 1.25 : (bigHeart ? 1.15 : 1))
                .onTapGesture { like(at: nil) }
                .onLongPressGesture(minimumDuration: 0.3) {
                    startSwell()
                } onPressingChanged: { pressing in
                    if !pressing { endSwell(cancelled: false) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: .mySentencesPageLike))
                .accessibilityValue(count.formatted())
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { like(at: nil) }
            }
            Button(action: onFeeling) {
                actionLabel(
                    row.feeling == nil && row.feelingNote == nil ? "square.and.pencil" : "star.fill",
                    text: String(localized: .mySentencesPageFeeling), tint: ink)
            }
            .buttonStyle(.plain)
            ShareLink(item: shareText) {
                actionLabel("square.and.arrow.up", text: String(localized: .mySentencesPageShare), tint: ink)
            }
            .buttonStyle(.plain)
        }
    }

    private var shareText: String {
        [row.text, row.bookTitle.map { "— \($0)" }].compactMap { $0 }.joined(separator: "\n")
    }

    private func actionLabel(_ systemImage: String, text: String, tint: Color) -> some View {
        VStack(spacing: DSSpacing.s1) {
            Image(systemName: systemImage)
                .imageScale(.large)
                .foregroundStyle(tint)
                .frame(width: DSSpacing.tapMin, height: DSSpacing.s8)
            Text(text)
                .dsTextStyle(.meta)
                .foregroundStyle(inkSecondary)
                .monospacedDigit()
        }
        .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
        .contentShape(.rect)
    }

    // MARK: 하트

    /// 한 번 누름. `location`이 있으면(두 번 탭) 그 자리에서 하트가 튄다.
    private func like(at location: CGPoint?) {
        let now = Date()
        combo = now.timeIntervalSince(lastLikeAt) < 0.7 ? combo + 1 : 1
        lastLikeAt = now
        HeartHaptics.shared.heartbeat(combo: combo)
        if combo.isMultiple(of: 10) { HeartHaptics.shared.pop() }
        DSMotion.perform(DSMotion.press) {
            likes.like(row.id)
            bigHeart = true
        }
        let amount = min(1 + combo / 3, 5)
        for _ in 0..<(location == nil ? amount : amount + 3) {
            bursts.append(
                Burst(
                    origin: location, dx: .random(in: -48...48),
                    dy: location == nil ? -150 : .random(in: -170 ... -90)))
        }
        if bursts.count > 40 { bursts.removeFirst(bursts.count - 40) }
        scheduleEnd(after: .milliseconds(800))
    }

    private func startSwell() {
        isSwelling = true
        let startCount = combo
        HeartHaptics.shared.startSwell()
        DSMotion.perform(DSMotion.press) {
            bigHeart = true
            swell = 1
        }
        swellTask?.cancel()
        swellTask = Task {
            var interval = 0.16
            var step = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                step += 1
                DSMotion.perform(DSMotion.press) {
                    likes.like(row.id)
                    combo = startCount + step
                    swell = min(1 + CGFloat(step) * 0.04, 2.4)
                }
                // 오래 누를수록 더 빨리 오른다.
                interval = max(0.04, interval * 0.93)
            }
        }
    }

    private func endSwell(cancelled: Bool) {
        guard isSwelling else { return }
        swellTask?.cancel()
        swellTask = nil
        HeartHaptics.shared.stopSwell()
        isSwelling = false
        guard !cancelled else { return }
        // 놓으면 펑: 강한 진동, 하트 버튼에서 하트가 사방으로 흩어진다.
        HeartHaptics.shared.pop()
        for index in 0..<14 {
            let angle = Double(index) / 14 * 2 * .pi
            bursts.append(Burst(origin: nil, dx: CGFloat(cos(angle)) * 90, dy: CGFloat(sin(angle)) * 90 - 60))
        }
        DSMotion.perform(DSMotion.press) { swell = 1 }
        lastLikeAt = Date()
        scheduleEnd(after: .milliseconds(500))
    }

    /// 마지막 누름 뒤 잠깐 지나면 가운데 하트를 닫는다.
    private func scheduleEnd(after delay: Duration) {
        let token = UUID()
        hideToken = token
        Task {
            try? await Task.sleep(for: delay)
            guard hideToken == token, !isSwelling else { return }
            DSMotion.perform {
                bigHeart = false
                combo = 0
            }
        }
    }
}

/// 누를 때마다 떠오르며 사라지는 작은 하트.
private struct FloatingHeart: View {
    let dx: CGFloat
    let dy: CGFloat
    let size: CGFloat
    @State private var risen = false

    var body: some View {
        Image(systemName: "heart.fill")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(DSColor.heart)
            .scaleEffect(risen ? 1.3 : 0.6)
            .offset(x: risen ? dx : 0, y: risen ? dy : 0)
            .opacity(risen ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { DSMotion.perform(DSMotion.gentle) { risen = true } }
    }
}

/// 한 장씩 보기에서 바로 여는 감상 시트. 저장한 감상을 먼저 받아 덮어쓰지 않게 한다.
struct QuickFeelingSheet: View {
    let highlightId: String
    @Environment(DataStore.self) private var store
    @Environment(AppModel.self) private var appModel
    @State private var editor: FeelingEditor?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if let editor {
                    Form { FeelingSection(editor: editor) }
                        .dsListBackground()
                        .feelingErrorToast(editor)
                } else if failed {
                    LoadFailedState(title: String(localized: .mySentencesFeelingSheetFailed)) {
                        Task { await load() }
                    }
                } else {
                    DSLoadingState()
                }
            }
            .navigationTitle(String(localized: .mySentencesPageFeeling))
            .navigationBarTitleDisplayMode(.inline)
        }
        // 감상은 고르는 대로 저장된다. 닫기 버튼 없이 끌어내려 닫는다(결산 시트와 같은 손잡이).
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await load() }
    }

    private func load() async {
        failed = false
        do {
            _ = try await store.loadHighlight(id: highlightId)
            editor = FeelingEditor(
                highlightId: highlightId, store: store, memoMaxLength: appModel.config?.feelingMemoMaxLength)
        } catch {
            failed = true
        }
    }
}
