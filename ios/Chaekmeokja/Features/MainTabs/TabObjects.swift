import DesignSystem
import SwiftUI

// 세 탭(서재, 문장, 해보기) 큰 제목 앞의 오브젝트. 그림은 부품 이미지(Assets TabObjects)이고 탭에 들어올 때마다 한 번 움직인다.
// 서재: 책이 떨어져 쌓인다. 문장: 형광펜이 줄을 칠하고 사라진다. 해보기: 체크가 그려진다.

/// 큰 제목 자리(iOS 26 `ToolbarItemPlacement.largeTitle`)를 "오브젝트 + 제목 글자"로 바꾼다.
/// 자리는 시스템이 잡으므로 검색창이 보이거나 숨어도, 목록을 올리거나 당겨도 큰 제목과 같이 움직인다.
/// 접힌 작은 제목과 뒤로 가기 이름은 `navigationTitle`을 그대로 쓴다.
private struct TabObjectTitleModifier<Object: View>: ViewModifier {
    let object: Object
    let title: String
    let isShown: Bool
    /// 탭에 들어올 때마다 늘려 오브젝트를 새로 만든다(움직임을 다시 튼다).
    @State private var visit = 0

    func body(content: Content) -> some View {
        content
            .toolbar {
                if isShown {
                    ToolbarItem(placement: .largeTitle) {
                        // 그림을 제목 글자 앞에 두고, 세로 가운데를 맞춘다.
                        HStack(spacing: DSSpacing.s2) {
                            object
                                .id(visit)
                                .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                            Text(title)
                                .font(.largeTitle.bold())
                                .accessibilityAddTraits(.isHeader)
                        }
                        // 큰 제목 자리는 위 여백이 없어 그림 윗부분이 상단 막대 선에 닿는다.
                        .padding(.top, DSSpacing.s3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .onAppear { visit += 1 }
    }
}

extension View {
    func tabObject(
        title: String, isShown: Bool = true, @ViewBuilder _ object: () -> some View
    ) -> some View {
        modifier(TabObjectTitleModifier(object: object(), title: title, isShown: isShown))
    }
}

// MARK: 움직임 도우미

/// 동작 줄이기를 켜면 처음부터 다 된 모습을 그린다.
@MainActor private func play(_ reduceMotion: Bool, after seconds: Double, _ animation: Animation, _ change: () -> Void)
    async
{
    if reduceMotion {
        change()
        return
    }
    // 탭을 떠나 뷰가 사라지면 남은 움직임은 돌리지 않는다.
    guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
    withAnimation(animation, change)
}

// MARK: 서재

/// 책 세 권이 아래부터 차례로 떨어져 쌓인다.
struct BookStackObject: View {
    @State private var landed = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let parts = ["tab_book_bottom", "tab_book_middle", "tab_book_top"]

    var body: some View {
        ZStack {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, name in
                Image(name)
                    .resizable()
                    .scaledToFit()
                    .offset(y: landed > index ? 0 : -46)
                    .opacity(landed > index ? 1 : 0)
            }
        }
        .task {
            for index in parts.indices {
                await play(reduceMotion, after: index == 0 ? 0.15 : 0.16, .spring(duration: 0.42, bounce: 0.38)) {
                    landed = index + 1
                }
            }
        }
    }
}

// MARK: 문장

/// 형광펜이 두 줄을 차례로 칠한 뒤 위로 빠져 사라진다.
struct HighlightPaperObject: View {
    /// 줄마다 칠한 정도(0...1).
    @State private var stroke: [CGFloat] = [0, 0]
    @State private var penShown = true
    @State private var penIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // 칠한 줄의 위치(종이 그림에서 비율).
    private let rows: [CGFloat] = [0.355, 0.638]
    private let fromX: CGFloat = 0.10
    private let toX: CGFloat = 0.62
    // 펜 그림에서 펜촉 위치(비율)와 종이 대비 크기.
    private let tip = CGPoint(x: 0.07, y: 0.95)
    private let penScale: CGFloat = 0.62

    var body: some View {
        Image("tab_paper_plain")
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { proxy in
                    let size = proxy.size
                    Image("tab_paper_marked")
                        .resizable()
                        .scaledToFit()
                        .mask(alignment: .topLeading) { reveal(size) }
                    pen(size)
                }
            }
            .task {
                await play(reduceMotion, after: 0.1, .easeOut(duration: 0.25)) { penIn = true }
                await play(reduceMotion, after: 0.15, .easeInOut(duration: 0.45)) { stroke[0] = 1 }
                await play(reduceMotion, after: 0.5, .easeInOut(duration: 0.45)) { stroke[1] = 1 }
                await play(reduceMotion, after: 0.55, .easeIn(duration: 0.35)) { penShown = false }
            }
    }

    /// 줄마다 왼쪽부터 칠한 만큼만 보이게 하는 가림막. 끝나면 칠한 종이가 다 보인다.
    private func reveal(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(rows.indices, id: \.self) { index in
                let top = index == 0 ? 0 : size.height * 0.5
                Rectangle()
                    .frame(
                        width: size.width * stroke[index],
                        height: size.height * 0.5
                    )
                    .offset(y: top)
                    .opacity(stroke[index] > 0 ? 1 : 0)
            }
        }
    }

    /// 펜촉이 지금 칠하는 곳에 오도록 펜을 놓는다.
    private func pen(_ size: CGSize) -> some View {
        let row = stroke[0] < 1 ? 0 : 1
        // 칠한 줄 끝(toX)에서 펜이 멈추고, 그 뒤는 가림막만 끝까지 간다.
        let x = size.width * min(max(stroke[row], fromX), toX)
        let y = size.height * rows[row]
        let width = size.width * penScale
        let height = width * 176 / 150
        return Image("tab_marker")
            .resizable()
            .frame(width: width, height: height)
            .offset(x: x - width * tip.x, y: y - height * tip.y)
            .offset(x: penShown ? 0 : 24, y: penShown ? (penIn ? 0 : -12) : -30)
            .opacity(penShown && penIn ? 1 : 0)
    }
}

// MARK: 해보기

/// 배지가 톡 튀어나오고 체크가 왼쪽에서 오른쪽으로 그려진다.
struct CheckBadgeObject: View {
    @State private var popped = false
    @State private var drawn: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Image("tab_badge").resizable().scaledToFit()
            Image("tab_checkmark")
                .resizable()
                .scaledToFit()
                .mask { CheckStroke(progress: drawn) }
        }
        // 둥근 배지는 꽉 차 보여 다른 탭 그림과 크기를 맞추려고 조금 줄인다.
        .padding(DSSpacing.s1)
        .scaleEffect(popped ? 1 : 0.6, anchor: .bottom)
        .opacity(popped ? 1 : 0)
        .task {
            await play(reduceMotion, after: 0.1, .spring(duration: 0.4, bounce: 0.45)) { popped = true }
            await play(reduceMotion, after: 0.25, .easeInOut(duration: 0.45)) { drawn = 1 }
        }
    }
}

/// 체크 그림의 획을 따라 `progress`만큼 그린 굵은 선. 마스크로만 쓴다(비율은 체크 그림에서 잰 값).
/// 선 굵기도 그림 크기에 비례해, 오브젝트 크기가 바뀌어도 그려지는 모습이 같다.
private struct CheckStroke: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: point(0.30, 0.49))
        path.addLine(to: point(0.44, 0.63))
        path.addLine(to: point(0.71, 0.35))
        let style = StrokeStyle(lineWidth: rect.width * 0.14, lineCap: .round, lineJoin: .round)
        return path.trimmedPath(from: 0, to: progress).strokedPath(style)
    }
}
