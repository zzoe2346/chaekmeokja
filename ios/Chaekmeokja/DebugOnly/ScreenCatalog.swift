#if DEBUG
    import Foundation
    import Observation
    import SwiftUI
    import UIKit

    /// 카탈로그의 한 줄. 화면 하나를 상태 하나로 연다.
    struct ScreenCatalogEntry: Identifiable, Hashable {
        let group: String
        let title: String
        let screen: Screen
        let state: ScreenState

        init(group: String, title: String, screen: Screen, state: ScreenState = .standard) {
            self.group = group
            self.title = title
            self.screen = screen
            self.state = state
        }

        var id: String { "\(screen.rawValue).\(state.rawValue)" }

        /// 이 줄을 여는 실행 인자.
        var arguments: [String] {
            state == .standard
                ? ["-screen", screen.rawValue] : ["-screen", screen.rawValue, "-state", state.rawValue]
        }
    }

    /// 카탈로그의 묶음 하나.
    struct ScreenCatalogGroup: Identifiable {
        let title: String
        let entries: [ScreenCatalogEntry]

        var id: String { title }
    }

    /// 화면×상태 목록. 앱 안 카탈로그(`-screen catalog`)와 스크린샷 갤러리 스크립트(`-catalogDump`)가 같이 읽는다.
    ///
    /// 새 화면은 `.standard` 줄 하나, 새 상태는 그 상태로 여는 줄 하나를 더한다. `ScreenCatalogTests`가 빠진 것을 잡는다.
    enum ScreenCatalog {
        static let entries: [ScreenCatalogEntry] = [
            .init(group: "되짚어 보기", title: "다 읽음", screen: .review),
            .init(group: "되짚어 보기", title: "읽는 중 섞임", screen: .review, state: .mixedDigesting),
            .init(group: "되짚어 보기", title: "못 읽음 섞임", screen: .review, state: .lowOcr),
            .init(group: "되짚어 보기", title: "올리는 중 2장", screen: .review, state: .uploading),
            .init(group: "되짚어 보기", title: "모두 읽는 중", screen: .review, state: .allDigesting),
            .init(group: "되짚어 보기", title: "AI 추천 받기", screen: .review, state: .recommendButton),
            .init(group: "되짚어 보기", title: "AI 추천 스스로 받기", screen: .review, state: .recommendButtonAuto),
            .init(group: "되짚어 보기", title: "찍을 때 고른 사진 있음", screen: .review, state: .capturePicked),
            .init(group: "되짚어 보기", title: "표시 없는 사진", screen: .review, state: .noMarks),

            .init(group: "찍은 직후 고르기", title: "확인 카드 고르기 줄", screen: .capture, state: .pickRow),
            .init(group: "찍은 직후 고르기", title: "시트 찾는 중", screen: .capture, state: .pickFinding),
            .init(group: "찍은 직후 고르기", title: "시트 고르기", screen: .capture, state: .pickChoosing),
            .init(group: "찍은 직후 고르기", title: "시트 못 읽음", screen: .capture, state: .pickUnreadable),
            .init(group: "찍은 직후 고르기", title: "시트 표시 없는 사진", screen: .capture, state: .noMarks),

            .init(group: "홈", title: "책 있음", screen: .library),
            .init(group: "홈", title: "읽는 책 없음", screen: .library, state: .empty),
            .init(group: "홈", title: "불러오기 실패", screen: .library, state: .failed),
            .init(group: "홈", title: "이어서 하기 더 보기", screen: .library, state: .morePending),
            .init(group: "서재", title: "책장", screen: .shelf),
            .init(group: "서재", title: "빈 책장", screen: .shelf, state: .empty),
            .init(group: "기록", title: "이번 달 기록", screen: .stats),
            .init(group: "기록", title: "빈 달", screen: .stats, state: .empty),
            .init(group: "기록", title: "불러오기 실패", screen: .stats, state: .failed),

            .init(group: "알림창과 안내", title: "사진 한도(독서 중)", screen: .reading, state: .photoLimit),
            .init(group: "알림창과 안내", title: "같은 책(책 추가)", screen: .bookAdd, state: .duplicate),
            .init(group: "알림창과 안내", title: "해보기 지움, 실행 취소", screen: .actions, state: .deletedToast),

            .init(group: "처리 중", title: "문장 탭 이어 받기", screen: .highlights, state: .loadingMore),
            .init(group: "처리 중", title: "책 고르기 이어 받기", screen: .bookPicker, state: .loadingMore),
            .init(group: "처리 중", title: "해보기 탭 이어 받기", screen: .actions, state: .loadingMore),
            .init(group: "처리 중", title: "책 고르기 독서 시작 중", screen: .bookPicker, state: .starting),
            .init(group: "처리 중", title: "책 추가 중", screen: .bookAdd, state: .adding),
            .init(group: "처리 중", title: "계정 지우는 중", screen: .accountDelete, state: .deleting),
            .init(group: "처리 중", title: "책 거르기 찾는 책 없음", screen: .bookFilter, state: .searchEmpty),

            .init(group: "화면 안 오류", title: "독서 취소 실패", screen: .reading, state: .cancelFailed),
            .init(group: "화면 안 오류", title: "문장 상세 지우기 실패", screen: .highlight, state: .deleteFailed),
            .init(group: "화면 안 오류", title: "책 상세 지우기 실패", screen: .book, state: .deleteFailed),
            .init(group: "화면 안 오류", title: "해보기 상세 지우기 실패", screen: .action, state: .deleteFailed),
            .init(group: "화면 안 오류", title: "해보기 탭 지우기 실패", screen: .actions, state: .deleteFailed),
            .init(group: "화면 안 오류", title: "계정 지우기 실패", screen: .accountDelete, state: .deleteFailed),
            .init(group: "화면 안 오류", title: "책 상세 문장 칸 실패", screen: .book, state: .highlightsFailed),
            .init(group: "화면 안 오류", title: "책 상세 404", screen: .book, state: .notFound),
            .init(group: "화면 안 오류", title: "해보기 상세 404", screen: .action, state: .notFound),
            .init(group: "화면 안 오류", title: "책 고르기 불러오기 실패", screen: .bookPicker, state: .failed),
            .init(group: "화면 안 오류", title: "시작 실패(서버 오류)", screen: .launchFailed, state: .failed),

            .init(group: "세션", title: "독서 중", screen: .reading),
            .init(group: "세션", title: "촬영", screen: .capture),
            .init(group: "세션", title: "해보기 제안", screen: .actionSuggest),
            .init(group: "세션", title: "독서 완료 요약", screen: .summary),
            .init(group: "세션", title: "독서 끝 결산, 울림과 해보기", screen: .summary, state: .wrap),
            .init(group: "세션", title: "독서부터 결산까지 한 번에", screen: .reading, state: .fullFlow),
            .init(group: "세션", title: "독서 중, 불러오는 중", screen: .reading, state: .sessionLoading),
            .init(group: "세션", title: "독서 중, 표지 그림 있는 책", screen: .reading, state: .coverPicture),
            .init(group: "세션", title: "촬영, 카메라 준비 중", screen: .capture, state: .sessionLoading),
            .init(group: "세션", title: "해보기 제안, 만드는 중", screen: .actionSuggest, state: .sessionLoading),
            .init(group: "세션", title: "독서 완료, 남긴 문장 없음", screen: .summary, state: .noSentences),

            .init(group: "결산 공유", title: "공유 시트", screen: .summary, state: .share),
            .init(group: "결산 공유", title: "S1 컷 셋, 영상 만듦", screen: .summary, state: .shareS1),
            .init(group: "결산 공유", title: "S2 형광펜, 영상 만듦", screen: .summary, state: .shareS2),
            .init(group: "결산 공유", title: "S3 표지 속으로, 영상 만듦", screen: .summary, state: .shareS3),
            .init(group: "결산 공유", title: "S4 분할 포스터, 영상 만듦", screen: .summary, state: .shareS4),
            .init(group: "결산 공유", title: "S5 카드 넘김, 영상 만듦", screen: .summary, state: .shareS5),
            .init(group: "결산 공유", title: "S6 초록 다듬기, 영상 만듦", screen: .summary, state: .shareS6),

            .init(group: "탭과 상세", title: "문장 탭", screen: .highlights),
            .init(group: "탭과 상세", title: "해보기 탭", screen: .actions),
            .init(group: "탭과 상세", title: "책 상세", screen: .book),
            .init(group: "탭과 상세", title: "책 상세, 다 읽음", screen: .book, state: .finishedBook),
            .init(group: "탭과 상세", title: "문장 상세", screen: .highlight),
            .init(group: "탭과 상세", title: "해보기 상세", screen: .action),
            .init(group: "탭과 상세", title: "복습 카드", screen: .reviewCard),
            .init(group: "탭과 상세", title: "오늘의 문장, 감상과 해보기", screen: .reviewCard, state: .withFeeling),
            .init(group: "탭과 상세", title: "오늘의 문장, 지운 문장", screen: .reviewCard, state: .notFound),
            .init(group: "탭과 상세", title: "문장 고치기, 쪽수 줄", screen: .highlight, state: .editing),

            .init(group: "시트", title: "책 추가", screen: .bookAdd),
            .init(group: "시트", title: "책 고르기", screen: .bookPicker),
            .init(group: "시트", title: "가이드", screen: .guide),
            .init(group: "시트", title: "책 거르기", screen: .bookFilter),

            .init(group: "시작과 설정", title: "로그인", screen: .signIn),
            .init(group: "시작과 설정", title: "로그인부터 첫 서재까지 한 번에", screen: .signIn, state: .firstEntry),
            .init(group: "시작과 설정", title: "약관 확인", screen: .agreement),
            .init(group: "시작과 설정", title: "업데이트 필요", screen: .updateRequired),
            .init(group: "시작과 설정", title: "시작 실패", screen: .launchFailed),
            .init(group: "시작과 설정", title: "시작 중", screen: .launching),
            .init(group: "시작과 설정", title: "설정", screen: .settings),
            .init(group: "시작과 설정", title: "계정 삭제 사유", screen: .accountDelete),
            .init(group: "시작과 설정", title: "오픈소스 라이선스", screen: .openSourceLicenses),
            .init(group: "시작과 설정", title: "컴포넌트 보기", screen: .gallery),
        ]

        /// 처음 나온 묶음 순서대로 묶은 줄.
        static var groups: [ScreenCatalogGroup] {
            var order: [String] = []
            for entry in entries where !order.contains(entry.group) { order.append(entry.group) }
            return order.map { group in ScreenCatalogGroup(title: group, entries: entries.filter { $0.group == group })
            }
        }

        /// `-screen catalog`.
        static func isRequested(_ arguments: [String]) -> Bool {
            guard let index = arguments.firstIndex(of: "-screen"), index + 1 < arguments.count else { return false }
            return arguments[index + 1] == "catalog"
        }

        /// 갤러리 스크립트가 읽는 줄. `entries` 순서대로 `묶음<TAB>제목<TAB>screen<TAB>state`.
        static func dumpLines() -> [String] {
            entries.map { "\($0.group)\t\($0.title)\t\($0.screen.rawValue)\t\($0.state.rawValue)" }
        }

        /// `-catalogDump`: `dumpLines()`를 표준 출력에 찍고 앱을 끝낸다.
        static func dumpIfRequested(_ arguments: [String]) {
            guard arguments.contains("-catalogDump") else { return }
            FileHandle.standardOutput.write(Data((dumpLines().joined(separator: "\n") + "\n").utf8))
            exit(0)
        }

        /// `-catalogOpen <id>`(예: `review.lowOcr`): 카탈로그를 열고 그 줄을 누른 것처럼 연다. 누르기 없이 확인할 때.
        static func requestedEntry(_ arguments: [String]) -> ScreenCatalogEntry? {
            guard let index = arguments.firstIndex(of: "-catalogOpen"), index + 1 < arguments.count else { return nil }
            return entries.first { $0.id == arguments[index + 1] }
        }
    }

    /// 앱 안 상태 카탈로그의 화면 모델. 연 화면이 있으면 그 화면, 없으면 목록.
    @MainActor
    @Observable
    final class ScreenCatalogModel {
        /// 지금 연 화면. 없으면 목록.
        private(set) var opened: ScreenLaunch?

        init() {}

        var groups: [ScreenCatalogGroup] { ScreenCatalog.groups }

        /// 줄을 누름. 그 화면·상태를 새 가짜 데이터로 연다.
        func open(_ entry: ScreenCatalogEntry) {
            opened = ScreenLaunch(entry.screen, state: entry.state)
        }

        /// "목록"을 누름.
        func close() {
            opened = nil
        }
    }

    /// 앱 안 상태 카탈로그. 줄을 누르면 그 상태의 진짜 화면을 전체 화면으로 열고, 왼쪽 "목록" 단추로 돌아온다.
    struct ScreenCatalogView: View {
        /// 개발 도구에서 연 카탈로그면 "닫기"를 보인다. `-screen catalog`로 열면 nil.
        let onClose: (() -> Void)?
        @State private var model = ScreenCatalogModel()

        init(onClose: (() -> Void)? = nil) {
            self.onClose = onClose
        }
        @State private var returnButton = CatalogReturnButton()

        var body: some View {
            NavigationStack {
                List {
                    ForEach(model.groups) { group in
                        Section(group.title) {
                            ForEach(group.entries) { entry in
                                Button {
                                    model.open(entry)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.title).foregroundStyle(.primary)
                                        Text(entry.arguments.joined(separator: " "))
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("화면 상태")
                .toolbar {
                    if let onClose {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("닫기", action: onClose)
                        }
                    }
                }
            }
            .task {
                if let entry = ScreenCatalog.requestedEntry(ProcessInfo.processInfo.arguments) {
                    model.open(entry)
                }
            }
            .fullScreenCover(isPresented: isOpen) {
                if let launch = model.opened {
                    ScreenLaunchView(launch: launch)
                }
            }
            .onChange(of: model.opened == nil) { _, isClosed in
                if isClosed {
                    returnButton.hide()
                } else {
                    returnButton.show { model.close() }
                }
            }
        }

        private var isOpen: Binding<Bool> {
            Binding(
                get: { model.opened != nil },
                set: { isOpen in
                    if !isOpen { model.close() }
                }
            )
        }
    }

    /// 연 화면 위, 알림창과 시트보다 위에 뜨는 작은 "목록" 단추.
    /// 화면 왼쪽 가운데의 작은 창 하나라 아래 화면의 손짓을 막지 않는다.
    @MainActor
    final class CatalogReturnButton {
        private var window: UIWindow?

        func show(
            title: String = "목록", accessibilityLabel: String = "목록으로", onTap: @escaping @MainActor () -> Void
        ) {
            guard window == nil,
                let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
            else { return }
            let bounds = scene.screen.bounds
            let window = UIWindow(windowScene: scene)
            let width: CGFloat = title.count > 2 ? 112 : 84
            window.frame = CGRect(x: 0, y: bounds.midY - 22, width: width, height: 44)
            window.windowLevel = .alert + 1
            let controller = UIViewController()
            var configuration = UIButton.Configuration.filled()
            configuration.title = title
            configuration.image = UIImage(systemName: "chevron.left")
            configuration.imagePadding = 2
            configuration.cornerStyle = .capsule
            configuration.baseBackgroundColor = .systemGray
            configuration.buttonSize = .mini
            let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in onTap() })
            button.accessibilityLabel = accessibilityLabel
            button.alpha = 0.85
            button.frame = CGRect(x: 4, y: 6, width: width - 8, height: 32)
            controller.view.addSubview(button)
            window.rootViewController = controller
            window.isHidden = false
            self.window = window
        }

        func hide() {
            window?.isHidden = true
            window = nil
        }
    }
#endif
