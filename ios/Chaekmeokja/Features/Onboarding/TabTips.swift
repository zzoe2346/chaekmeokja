import DesignSystem
import Observation
import SwiftUI

/// 탭 첫 방문 안내가 비출 자리. 화면이 `.tipAnchor(_:)`로 전역 좌표를 알린다.
enum TipAnchor: Hashable {
    /// 홈 히어로의 독서 시작 버튼("책 고르기", "이 책으로 독서 시작").
    case homeStart
    /// 서재 첫 책 표지.
    case shelfBook
    /// 문장 탭 쇼츠의 모아 보기 버튼. 쇼츠가 보일 때(문장이 있을 때)만 있다.
    case shortsList
}

/// 탭 첫 방문 안내의 자리와 단계. `AppModel`이 하나 갖는다.
@MainActor
@Observable
final class TabTips {
    private(set) var frames: [TipAnchor: CGRect] = [:]
    /// 홈 안내 단계(0: 독서 시작 버튼, 1: 스캔 버튼).
    var homeStep = 0
    /// 서재 안내 단계(0: 책, 1: + 버튼).
    var shelfStep = 0
    /// 문장 탭 안내 단계(0: 넘기기, 1: 모아 보기).
    var shortsStep = 0
    /// 서재 안내의 "책 더하기". 서재가 보고 책 추가 시트를 연다.
    var shelfAddRequested = false
    /// 안내를 다 봤을 때 다시 그리게 하는 값(기기 저장소는 관찰되지 않는다).
    private(set) var revision = 0

    /// 자리마다 마지막으로 알린 화면. 다시 그려진 화면이 먼저 알리고 옛 화면이 늦게 사라져도 새 자리를 지우지 않는다.
    private var owners: [TipAnchor: UUID] = [:]

    func setFrame(_ frame: CGRect?, for anchor: TipAnchor) {
        guard frames[anchor] != frame else { return }
        frames[anchor] = frame
    }

    func setFrame(_ frame: CGRect, for anchor: TipAnchor, owner: UUID) {
        owners[anchor] = owner
        setFrame(frame, for: anchor)
    }

    /// `owner`가 아직 그 자리의 주인일 때만 지운다.
    func clearFrame(for anchor: TipAnchor, owner: UUID) {
        guard owners[anchor] == owner else { return }
        owners[anchor] = nil
        setFrame(nil, for: anchor)
    }

    func didChangeMarks() {
        homeStep = 0
        shelfStep = 0
        shortsStep = 0
        revision += 1
    }
}

extension View {
    /// 탭 첫 방문 안내가 비출 자리를 알린다. 사라지면 지운다.
    func tipAnchor(_ anchor: TipAnchor, enabled: Bool = true) -> some View {
        modifier(TipAnchorModifier(anchor: anchor, enabled: enabled))
    }
}

private struct TipAnchorModifier: ViewModifier {
    let anchor: TipAnchor
    let enabled: Bool
    @Environment(AppModel.self) private var appModel
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        if enabled {
            content
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: { frame in
                    appModel.tabTips.setFrame(frame, for: anchor, owner: owner)
                }
                .onDisappear { appModel.tabTips.clearFrame(for: anchor, owner: owner) }
        } else {
            content
        }
    }
}

/// 탭 첫 방문 안내(온보딩 TipScan, TipShelf, TipShorts 보드). 탭 바까지 덮는다.
/// 홈은 독서 시작 버튼과 스캔 버튼 2개, 서재는 책과 + 버튼 2개, 문장 탭은 넘기기와 모아 보기 2개(문장이 0개면 띄우지 않는다).
/// 처음 한 번만 뜬다(`OnboardingStore`). 설정 > 도움말 "안내 다시 보기"가 되살린다.
struct TabTipOverlay: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let tips = appModel.tabTips
        let store = appModel.onboardingStore
        // 저장소는 관찰되지 않아 revision을 읽어 다시 그린다.
        let _ = tips.revision
        ZStack {
            if appModel.cover == nil, appModel.state == .main {
                switch appModel.selectedTab {
                case .home where !store.hasSeen(.scan) && !appModel.isOnboardingPending:
                    homeTip(tips)
                case .library where !store.hasSeen(.shelf):
                    shelfTip(tips)
                case .highlights where !store.hasSeen(.shorts) && tips.frames[.shortsList] != nil:
                    shortsTip(tips)
                default:
                    EmptyView()
                }
            }
        }
        .dsAnimation(value: tips.shelfStep)
        .dsAnimation(value: tips.shortsStep)
        .dsAnimation(value: tips.revision)
    }

    private func done(_ mark: OnboardingStore.Mark) {
        appModel.onboardingStore.markSeen(mark)
        appModel.tabTips.didChangeMarks()
    }

    // MARK: 홈: 독서 시작 버튼, 스캔 버튼

    /// 홈 1/2: 히어로의 독서 시작 버튼. 버튼이 아직 자리를 알리지 않았으면 2/2(스캔)부터.
    @ViewBuilder
    private func homeTip(_ tips: TabTips) -> some View {
        if tips.homeStep == 0, let button = tips.frames[.homeStart] {
            // 안내만 한다. 비춘 버튼을 눌러도 책 고르기를 열지 않고 다음 안내로 간다.
            DSCoachMark(
                hole: button.insetBy(dx: -6, dy: -6), cornerRadius: button.height / 2 + 6, holeMode: .intercept,
                onHoleTap: { tips.homeStep = 1 }
            ) {
                DSCoachTip(
                    step: coachStepText(1, 2), title: String(localized: .tipHomeStartTitle),
                    message: String(localized: .tipHomeStartBody),
                    skipTitle: String(localized: .coachSkip), onSkip: { done(.scan) }
                ) {
                    Button(String(localized: .coachGotIt)) { tips.homeStep = 1 }
                        .dsPrimary()
                }
            }
            .transition(DSTransition.fade)
        } else {
            scanTip(showsStep: tips.homeStep == 1)
        }
    }

    /// 탭 바의 스캔 버튼은 시스템이 그려 자리를 받을 수 없다. 화면 오른쪽 아래 탭 바 원 자리를 비춘다.
    /// `showsStep`이면 "2 / 2"를 단다(1/2를 보고 왔을 때).
    private func scanTip(showsStep: Bool) -> some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let bottomInset = proxy.safeAreaInsets.bottom
            let size = Self.scanButtonSize
            let hole = CGRect(
                x: frame.maxX - Self.scanButtonTrailing - size,
                y: frame.maxY + bottomInset - Self.scanButtonBottom - size,
                width: size, height: size)
            // 안내만 한다. 비춘 자리를 눌러도 카메라를 열지 않고 안내만 닫는다.
            DSCoachMark(
                hole: hole, cornerRadius: size / 2, holeMode: .intercept,
                onHoleTap: { done(.scan) }
            ) {
                DSCoachTip(
                    step: showsStep ? coachStepText(2, 2) : nil,
                    title: String(localized: .tipScanTitle), message: String(localized: .tipScanBody)
                ) {
                    Button(String(localized: .coachGotIt)) { done(.scan) }
                        .dsPrimary()
                }
            }
        }
        .transition(DSTransition.fade)
    }

    /// 탭 바 스캔 원의 지름과 화면 오른쪽·아래에서 떨어진 거리(iOS 26 떠 있는 탭 바).
    static let scanButtonSize: CGFloat = 62
    static let scanButtonTrailing: CGFloat = 21
    static let scanButtonBottom: CGFloat = 21

    // MARK: 서재

    @ViewBuilder
    private func shelfTip(_ tips: TabTips) -> some View {
        let step = tips.frames[.shelfBook] == nil ? max(tips.shelfStep, 1) : tips.shelfStep
        if step == 0, let book = tips.frames[.shelfBook] {
            DSCoachMark(
                hole: book.insetBy(dx: -8, dy: -8), cornerRadius: DSRadius.md, holeMode: .intercept,
                onHoleTap: { tips.shelfStep = 1 }
            ) {
                DSCoachTip(
                    step: coachStepText(1, 2), title: String(localized: .tipShelfBookTitle),
                    message: String(localized: .tipShelfBookBody),
                    skipTitle: String(localized: .coachSkip), onSkip: { done(.shelf) }
                ) {
                    Button(String(localized: .coachGotIt)) { tips.shelfStep = 1 }
                        .dsPrimary()
                }
            }
            .transition(DSTransition.fade)
        } else {
            shelfAddTip(tips)
        }
    }

    /// 서재 2/2: 내비게이션 바의 + 버튼. 바 버튼은 시스템이 그려 전역 자리를 믿을 수 없어,
    /// 스캔 버튼처럼 화면 오른쪽 위에서 떨어진 거리로 비춘다(+ 오른쪽에 설정 버튼 하나).
    private func shelfAddTip(_ tips: TabTips) -> some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let size = Self.barButtonSize
            let hole = CGRect(
                x: frame.maxX - Self.barButtonTrailing - size,
                y: frame.minY + Self.barButtonTop,
                width: size, height: size)
            DSCoachMark(
                hole: hole.insetBy(dx: -2, dy: -2), cornerRadius: size / 2 + 2, holeMode: .intercept,
                onHoleTap: {
                    done(.shelf)
                    tips.shelfAddRequested = true
                }
            ) {
                DSCoachTip(
                    step: coachStepText(2, 2), title: String(localized: .tipShelfAddTitle),
                    message: String(localized: .tipShelfAddBody),
                    skipTitle: String(localized: .coachSkip), onSkip: { done(.shelf) }
                ) {
                    Button(String(localized: .tipShelfAddButton)) {
                        done(.shelf)
                        tips.shelfAddRequested = true
                    }
                    .dsPrimary()
                }
            }
        }
        .transition(DSTransition.fade)
    }

    /// 서재 + 버튼(유리 원)의 지름과, 안전 영역 위·화면 오른쪽에서 떨어진 거리(iOS 26 내비게이션 바).
    static let barButtonSize: CGFloat = DSSpacing.tapMin
    static let barButtonTrailing: CGFloat = 70
    static let barButtonTop: CGFloat = 1

    // MARK: 문장 탭

    @ViewBuilder
    private func shortsTip(_ tips: TabTips) -> some View {
        if tips.shortsStep == 0 {
            // 1/2: 비출 자리 없이 가운데 카드. 화살표로 위로 넘기기를 보인다.
            DSCoachMark(hole: nil) {
                VStack(spacing: DSSpacing.s4) {
                    DSSwipeUpArrow()
                        .foregroundStyle(DSColor.onCamera)
                    DSCoachTip(
                        step: coachStepText(1, 2), title: String(localized: .tipShortsSwipeTitle),
                        message: String(localized: .tipShortsSwipeBody),
                        skipTitle: String(localized: .coachSkip), onSkip: { done(.shorts) }
                    ) {
                        Button(String(localized: .coachGotIt)) { tips.shortsStep = 1 }
                            .dsPrimary()
                    }
                }
            }
            .transition(DSTransition.fade)
        } else if let list = tips.frames[.shortsList] {
            DSCoachMark(
                hole: list, cornerRadius: list.height / 2, holeMode: .passThrough
            ) {
                DSCoachTip(
                    step: coachStepText(2, 2), title: String(localized: .tipShortsListTitle),
                    message: String(localized: .tipShortsListBody),
                    skipTitle: String(localized: .coachSkip), onSkip: { done(.shorts) }
                ) {
                    Button(String(localized: .coachGotIt)) { done(.shorts) }
                        .dsPrimary()
                }
            }
            .transition(DSTransition.fade)
        }
    }
}

/// 안내 카드의 단계 글자("2 / 2"). 숫자뿐이라 문구 카탈로그에 두지 않는다.
func coachStepText(_ number: Int, _ total: Int) -> String {
    "\(number) / \(total)"
}
