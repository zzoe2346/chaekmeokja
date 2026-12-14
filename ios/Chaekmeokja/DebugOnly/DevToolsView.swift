#if DEBUG
    import APIClient
    import DesignSystem
    import Foundation
    import Observation
    import SwiftUI
    import UIKit

    /// 개발 도구 시트의 화면 모델(Debug 빌드만). 있는 API만 쓴다.
    @MainActor
    @Observable
    final class DevToolsModel {
        /// QA 데이터가 든 개발 계정(`scripts/dev/qa-seed.sql`).
        static let qaAccount = "tester"
        /// 감상을 채울 최근 문장 수.
        static let fillCount = 15

        private let appModel: AppModel
        private let dataStore: DataStore
        private let defaults: UserDefaults
        private let onOpenCatalog: @MainActor () -> Void
        private let onOpenProduction: @MainActor (Screen, ScreenState) -> Void

        /// 계정을 바꾸면 늘어난다. `currentAccount`를 화면이 다시 읽게 한다.
        private var accountChanges = 0

        /// 지금 개발 계정 이름. 저장한 이름이 없으면 QA 계정.
        var currentAccount: String {
            _ = accountChanges
            return defaults.string(forKey: SignInModel.developmentNameKey) ?? Self.qaAccount
        }
        /// 시트 안 결과 한 줄.
        private(set) var notice: String?
        private(set) var isWorking = false

        init(
            appModel: AppModel, dataStore: DataStore, defaults: UserDefaults,
            openCatalog: @escaping @MainActor () -> Void,
            openProduction: @escaping @MainActor (Screen, ScreenState) -> Void = { _, _ in }
        ) {
            self.appModel = appModel
            self.dataStore = dataStore
            self.defaults = defaults
            self.onOpenCatalog = openCatalog
            self.onOpenProduction = openProduction
        }

        // MARK: 계정

        /// 로그아웃 뒤 `name` 계정으로 개발 로그인한다. 빈 이름이면 아무것도 하지 않는다.
        func switchAccount(to name: String) async {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !name.isEmpty else { return }
            isWorking = true
            defer { isWorking = false }
            switch await appModel.logout() {
            case .done:
                // 로그아웃이 된 뒤에만 저장한다. 막히면 지금 계정 표시가 그대로 맞다.
                defaults.set(name, forKey: SignInModel.developmentNameKey)
                accountChanges += 1
            case .blocked(let count):
                notice = "안 올라간 사진 \(count)장이 있어 로그아웃하지 못했음"
                return
            case .ignored:
                notice = "로그인이나 로그아웃이 도는 중임. 잠시 뒤 다시 할 것"
                return
            }
            do {
                try await appModel.signInForDevelopment(name: name)
                notice = "\(name) 계정으로 들어갔음"
            } catch {
                notice = "\(name) 계정으로 들어가지 못했음. 서버의 AUTH_DEV_LOGIN을 볼 것"
            }
        }

        // MARK: 온보딩

        /// 새 게스트로 온보딩을 처음부터. 서버 로그아웃 뒤 로컬 온보딩·안내 상태를 지우고 첫 화면으로.
        func restartOnboarding() async {
            isWorking = true
            defer { isWorking = false }
            await appModel.restartOnboardingForDevelopment()
        }

        /// 안내(코치마크) 네 가지를 모두 안 본 상태로.
        func resetCoachMarks() {
            appModel.onboardingStore.resetMarks()
            appModel.tabTips.didChangeMarks()
            notice = "안내를 모두 안 본 상태로 되돌렸음"
        }

        /// 홈 "문장 고르기 체험" 카드를 보이거나 숨긴다(✕로 닫은 것을 되돌린다).
        func setTryCard(shown: Bool) {
            appModel.onboardingStore.tryCardDismissed = !shown
            appModel.refreshTryCard()
            notice = shown ? "홈 체험 카드를 다시 보이게 했음" : "홈 체험 카드를 숨겼음"
        }

        /// 온보딩 한 단계로 바로 감. 예시 책이 없으면 서버가 만든다.
        func jump(_ step: AppModel.OnboardingStep) async {
            await appModel.jumpToOnboardingStep(step)
        }

        // MARK: 카탈로그

        func openCatalog() {
            onOpenCatalog()
        }

        // MARK: 가짜 데이터 화면

        /// 화면 하나를 가짜 데이터로 연다(`ScreenLaunch`). 서버를 부르지 않는다.
        func openScreen(_ screen: Screen, _ state: ScreenState) {
            onOpenProduction(screen, state)
        }

        // MARK: 결산 공유

        /// 가짜 결산 조건(표지 그림, 남긴 문장 수, 독서 시간).
        var shareOptions = FinishShareFakeOptions()
        /// 열린 공유 시트. 실제 결산과 같은 시트다.
        private(set) var share: FinishShareModel?

        /// 고른 조건의 가짜 결산 값.
        var fakeShareData: FinishShareData { FinishShareFixtures.data(shareOptions) }

        /// 고른 조건의 가짜 표지 그림(앱이 그린 것). 표지 그림 없음이면 nil(색 표지).
        func fakeShareCover() -> UIImage? {
            shareOptions.hasCover ? FinishShareFixtures.coverImage() : nil
        }

        /// 고른 조건의 가짜 결산으로 공유 시트를 연다. 서버를 부르지 않는다.
        func openFakeShare() {
            share = FinishShareModel(data: fakeShareData, cover: fakeShareCover(), loadCover: { _ in nil })
        }

        /// 로그인한 계정의 가장 최근 끝난 독서 결산으로 공유 시트를 연다. 책 목록, 책 상세(세션), 세션 요약,
        /// 그 책 문장 목록만 부른다(결산 화면과 같은 API).
        func openRecentShare() async {
            isWorking = true
            defer { isWorking = false }
            do {
                var books: [Book] = []
                for status in [BookStatus.reading, .finished] {
                    books += try await appModel.booksAPI.books(status: status, cursor: nil, limit: Self.recentBookLimit)
                        .items
                }
                let recent = books.filter { $0.lastReadAt != nil }
                    .sorted { ($0.lastReadAt ?? .distantPast) > ($1.lastReadAt ?? .distantPast) }
                    .prefix(Self.recentBookLimit)
                var latest: (book: BookDetail, session: BookSession)?
                for book in recent {
                    let detail = try await dataStore.loadBook(id: book.id)
                    guard let session = detail.sessions.max(by: { $0.endedAt < $1.endedAt }) else { continue }
                    if latest.map({ session.endedAt > $0.session.endedAt }) ?? true {
                        latest = (detail, session)
                    }
                }
                guard let latest else {
                    notice = "끝난 독서가 없음. 먼저 독서를 한 번 마칠 것"
                    return
                }
                let summary = try await appModel.sessionSummaryAPI.summary(sessionId: latest.session.id)
                var sentences: [FinishShareData.Sentence] = []
                if summary.savedCount > 0 {
                    // 결산 화면처럼 이 책 문장(최신순)의 앞 savedCount개를 저장 순서로 뒤집는다.
                    let page = try await dataStore.loadHighlights(
                        bookId: latest.book.id, query: nil, cursor: nil, limit: summary.savedCount)
                    sentences = page.items.prefix(summary.savedCount).reversed()
                        .map { FinishShareData.Sentence(text: $0.text, rating: $0.feeling?.rating) }
                }
                share = FinishShareModel(
                    data: FinishShareData.make(
                        sessionDate: latest.session.startedAt, summary: summary, book: latest.book,
                        bookId: latest.book.id, fallbackTitle: nil, sentences: sentences))
            } catch {
                notice = "최근 독서를 받지 못했음. 서버가 켜져 있는지 볼 것"
            }
        }

        func closeShare() {
            share = nil
        }

        /// 최근 독서를 찾을 때 볼 책 수(읽는 중, 다 읽은 책 각각).
        static let recentBookLimit = 10

        // MARK: 감상

        /// 최근 문장 `fillCount`개에 울림·감정·한 줄 감상을 무작위로 저장한다.
        func fillFeelings() async {
            isWorking = true
            defer { isWorking = false }
            do {
                let highlights = try await dataStore.loadHighlights(
                    bookId: nil, query: nil, cursor: nil, limit: Self.fillCount
                ).items
                guard !highlights.isEmpty else {
                    notice = "채울 문장이 없음. 먼저 QA 데이터 계정으로 바꿀 것"
                    return
                }
                for highlight in highlights {
                    let emotions = Array(FeelingEmotion.allCases.shuffled().prefix(Int.random(in: 1...3)))
                    _ = try await dataStore.saveHighlightFeeling(
                        id: highlight.id, rating: Int.random(in: 1...5), emotions: emotions,
                        memo: Self.sampleMemos.randomElement() ?? Self.sampleMemos[0])
                }
                notice = "최근 문장 \(highlights.count)개에 감상을 채웠음"
            } catch {
                notice = "감상을 채우지 못했음. 서버가 켜져 있는지 볼 것"
            }
        }

        /// 내 문장 전부의 감상을 지운다. 빈 감상을 저장하면 서버가 감상을 지운다.
        func clearFeelings() async {
            isWorking = true
            defer { isWorking = false }
            var cleared = 0
            do {
                var cursor: String?
                repeat {
                    let page = try await dataStore.loadHighlights(bookId: nil, query: nil, cursor: cursor)
                    for highlight in page.items {
                        _ = try await dataStore.saveHighlightFeeling(
                            id: highlight.id, rating: nil, emotions: [], memo: "")
                        cleared += 1
                    }
                    cursor = page.nextCursor
                } while cursor != nil
                notice = "문장 \(cleared)개의 감상을 지웠음"
            } catch {
                notice = "감상을 지우다 멈췄음(\(cleared)개 지움). 서버가 켜져 있는지 볼 것"
            }
        }

        static let sampleMemos = [
            "결론부터 말하려는 내 버릇이 떠올랐다",
            "오늘 회의에서 써 보고 싶다",
            "예전에 읽었을 때와 다르게 읽힌다",
            "왜 이 문장에 밑줄을 쳤는지 잊지 말자",
            "천천히 다시 읽고 싶은 문장",
        ]
    }

    /// 렌치 버튼을 누르면 뜨는 개발 도구 시트(Debug 빌드만).
    struct DevToolsView: View {
        @State var model: DevToolsModel
        let onClose: () -> Void
        @State private var isAskingName = false
        @State private var nameText = ""
        @State private var isConfirmingClear = false

        private func jump(_ step: AppModel.OnboardingStep) {
            onClose()
            Task { await model.jump(step) }
        }

        var body: some View {
            NavigationStack {
                List {
                    if let notice = model.notice {
                        Section { Text(notice).font(.footnote).foregroundStyle(.secondary) }
                    }

                    Section {
                        LabeledContent("지금 개발 계정", value: model.currentAccount)
                        Button("QA 데이터 계정으로 바꾸기 (\(DevToolsModel.qaAccount))") {
                            Task { await model.switchAccount(to: DevToolsModel.qaAccount) }
                        }
                        Button("다른 이름으로 바꾸기") {
                            nameText = ""
                            isAskingName = true
                        }
                    } header: {
                        Text("계정")
                    } footer: {
                        Text("\(DevToolsModel.qaAccount) 계정에는 QA 데이터가 들어 있음(scripts/dev/qa-seed.sql).")
                    }

                    Section {
                        Button("온보딩 처음부터 (새 게스트)") {
                            onClose()
                            Task { await model.restartOnboarding() }
                        }
                        Button("안내(코치마크) 모두 다시 보기") { model.resetCoachMarks() }
                        Button("홈 체험 카드 다시 보이기") { model.setTryCard(shown: true) }
                        Button("홈 체험 카드 숨기기") { model.setTryCard(shown: false) }
                        Button("영상으로 가기") { jump(.video) }
                        Button("예시 책 되짚어 보기로 가기") { jump(.review) }
                        Button("예시 책 결산으로 가기") { jump(.summary) }
                    } header: {
                        Text("온보딩")
                    } footer: {
                        Text("단계로 가기는 서버를 부름. 예시 책이 없으면 지금 계정에 만듦")
                    }

                    Section {
                        Button("로그인부터 첫 서재까지") { model.openScreen(.signIn, .firstEntry) }
                        Button("독서부터 결산까지") { model.openScreen(.reading, .fullFlow) }
                    } header: {
                        Text("가짜 흐름")
                    } footer: {
                        Text("가짜 데이터로 연 실제 화면을 처음부터 끝까지 지나감. 서버를 부르지 않음. Apple로 계속하기도 가짜로 바로 됨. 왼쪽 가운데 \"개발 도구\"로 돌아옴")
                    }

                    Section {
                        Button("공유 시트 열기 (가짜 결산)") { model.openFakeShare() }
                        Toggle("표지 그림 있음", isOn: $model.shareOptions.hasCover)
                        Picker("남긴 문장", selection: $model.shareOptions.sentences) {
                            Text("0개").tag(FinishShareFakeOptions.Sentences.none)
                            Text("1개").tag(FinishShareFakeOptions.Sentences.one)
                            Text("여러 개 (긴 문장 포함)").tag(FinishShareFakeOptions.Sentences.many)
                        }
                        Picker("독서 시간", selection: $model.shareOptions.readLength) {
                            Text("3분").tag(FinishShareFakeOptions.ReadLength.short)
                            Text("58분").tag(FinishShareFakeOptions.ReadLength.standard)
                            Text("2시간 10분").tag(FinishShareFakeOptions.ReadLength.long)
                        }
                        Button("내 최근 독서로 열기") {
                            Task { await model.openRecentShare() }
                        }
                        NavigationLink("시안 미리보기") {
                            List(FinishShareStyle.allCases) { style in
                                NavigationLink("\(style.rawValue) \(style.title)") {
                                    FinishShareStylePreview(
                                        style: style, data: model.fakeShareData, cover: model.fakeShareCover())
                                }
                            }
                            .navigationTitle("시안 미리보기")
                        }
                    } header: {
                        Text("결산 공유")
                    } footer: {
                        Text(
                            "가짜 결산은 위 조건으로 실제 결산과 같은 공유 시트를 엶(시안, 소개할 문장 고르기, 공유하기). 서버를 부르지 않음. 최근 독서는 지금 계정의 가장 최근 끝난 독서 결산. 미리보기는 위 조건으로 시안 하나를 되풀이 재생"
                        )
                    }

                    Section("감상") {
                        Button("최근 문장 \(DevToolsModel.fillCount)개에 감상 채우기") {
                            Task { await model.fillFeelings() }
                        }
                        Button("감상 모두 지우기", role: .destructive) { isConfirmingClear = true }
                    }

                    Section {
                        Button("화면 카탈로그 열기") { model.openCatalog() }
                        NavigationLink("컴포넌트 보기") { ComponentGallery() }
                    } header: {
                        Text("화면 하나씩 보기")
                    } footer: {
                        Text("카탈로그는 -screen catalog와 같은 목록. 화면마다 가짜 데이터 상태를 골라 엶. 서버를 부르지 않음")
                    }
                }
                .disabled(model.isWorking)
                .finishShareSheet(model: model.share) { model.closeShare() }
                .navigationTitle("개발 도구")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("닫기", action: onClose)
                    }
                    if model.isWorking {
                        ToolbarItem(placement: .topBarTrailing) { ProgressView() }
                    }
                }
                .confirmationDialog(
                    "지금 계정의 문장 감상을 모두 지울까요", isPresented: $isConfirmingClear, titleVisibility: .visible
                ) {
                    Button("감상 모두 지우기", role: .destructive) {
                        Task { await model.clearFeelings() }
                    }
                }
                .alert("개발 계정 이름", isPresented: $isAskingName) {
                    TextField("영문 소문자, 숫자, -", text: $nameText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("취소", role: .cancel) {}
                    Button("바꾸기") {
                        let name = nameText
                        Task { await model.switchAccount(to: name) }
                    }
                }
            }
        }
    }
#endif
