#if DEBUG
    import APIClient
    import DesignSystem
    import Foundation
    import Observation
    import SwiftUI

    /// 독서 마침 흐름의 단계(SEO-285). 단계마다 시제품과 프로덕션 화면(가짜 데이터)을 나란히 연다.
    enum FlowCompareStage: String, CaseIterable, Identifiable {
        case feeling
        case lifeMoment
        case wrap

        var id: String { rawValue }

        var title: String {
            switch self {
            case .feeling: "울림 장"
            case .lifeMoment: "인생문장 순간"
            case .wrap: "결산 장"
            }
        }

        /// 시제품을 여는 곳.
        var prototypeStart: ProtoStart {
            switch self {
            case .feeling: .feeling
            case .lifeMoment: .life
            case .wrap: .wrap
            }
        }

        /// 프로덕션 화면. `-screen`·`-state`와 카탈로그 줄이 같다.
        var productionScreen: Screen {
            switch self {
            case .feeling, .lifeMoment: .feelingStep
            case .wrap: .summary
            }
        }

        var productionState: ScreenState {
            switch self {
            case .feeling: .standard
            case .lifeMoment: .lifeMoment
            case .wrap: .wrap
            }
        }
    }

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
        private let onOpenPrototype: @MainActor (FlowPrototypeRequest) -> Void
        private let onOpenProduction: @MainActor (Screen, ScreenState) -> Void

        // 독서 마침 흐름 시제품 설정.
        var prototypeCount = 3
        var prototypeSlow = false
        var prototypeHaptics = true
        var prototypeUsesMine = false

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
            openPrototype: @escaping @MainActor (FlowPrototypeRequest) -> Void = { _ in },
            openProduction: @escaping @MainActor (Screen, ScreenState) -> Void = { _, _ in }
        ) {
            self.appModel = appModel
            self.dataStore = dataStore
            self.defaults = defaults
            self.onOpenCatalog = openCatalog
            self.onOpenPrototype = openPrototype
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

        // MARK: 처음 상태

        /// 다음 서재 진입 때 사용 안내가 다시 뜨게 한다.
        func resetGuide() {
            defaults.removeObject(forKey: "hasSeenGuide")
            notice = "서재로 돌아가면 사용 안내가 다시 뜸"
        }

        // MARK: 카탈로그

        func openCatalog() {
            onOpenCatalog()
        }

        // MARK: 시제품

        /// 독서 마침 흐름 시제품을 연다. 내 문장을 쓰면 최근 문장을 받고, 못 받으면 예시 문장을 쓴다. 저장은 하지 않는다.
        func openPrototype(_ start: ProtoStart) async {
            var sentences = Array(FlowPrototypeRequest.samples.prefix(prototypeCount))
            if prototypeUsesMine {
                isWorking = true
                defer { isWorking = false }
                if let items = try? await dataStore.loadHighlights(
                    bookId: nil, query: nil, cursor: nil, limit: prototypeCount
                ).items, !items.isEmpty {
                    sentences = items.map { ProtoSentence(text: $0.text, page: "내 문장") }
                } else {
                    notice = "내 문장을 받지 못해 예시 문장으로 열었음"
                }
            }
            onOpenPrototype(
                FlowPrototypeRequest(
                    sentences: sentences, start: start, slowness: prototypeSlow ? 1.8 : 1,
                    haptics: prototypeHaptics))
        }

        /// 그 단계의 프로덕션 화면을 가짜 데이터로 연다(`ScreenLaunch`). 서버를 부르지 않는다.
        /// 울림 장 문장 길이. 고른 값은 `UserDefaults`에 남아 다음에 열 때도 쓴다.
        var feelingLength: FeelingSentenceLength {
            get {
                _ = feelingLengthChanges
                return defaults.string(forKey: FeelingSentenceLength.defaultsKey)
                    .flatMap(FeelingSentenceLength.init(rawValue:)) ?? .short
            }
            set {
                defaults.set(newValue.rawValue, forKey: FeelingSentenceLength.defaultsKey)
                feelingLengthChanges += 1
            }
        }
        private var feelingLengthChanges = 0

        /// 고른 길이의 문장으로 울림 장을 연다. `released`면 첫 장의 기둥을 맨 위(인생문장)에 놓고 연다.
        func openFeelingStep(released: Bool) {
            onOpenProduction(.feelingStep, released ? .lifeMoment : .standard)
        }

        func openProduction(_ stage: FlowCompareStage) {
            onOpenProduction(stage.productionScreen, stage.productionState)
        }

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

                    Section("처음 상태") {
                        Button("사용 안내 다시 보기로 되돌리기") { model.resetGuide() }
                    }

                    Section {
                        Button("화면 카탈로그 열기") { model.openCatalog() }
                        NavigationLink("컴포넌트 보기") { ComponentGallery() }
                    } header: {
                        Text("가짜 데이터 화면")
                    } footer: {
                        Text("카탈로그는 -screen catalog와 같은 목록. 서버를 부르지 않음. 위 \"닫기\"로 돌아옴")
                    }

                    Section {
                        ForEach(FlowCompareStage.allCases) { stage in
                            LabeledContent(stage.title) {
                                HStack(spacing: 16) {
                                    Button("시제품") {
                                        Task { await model.openPrototype(stage.prototypeStart) }
                                    }
                                    Button("프로덕션") { model.openProduction(stage) }
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    } header: {
                        Text("시제품과 프로덕션 비교")
                    } footer: {
                        Text("프로덕션은 가짜 데이터로 연 실제 화면. 서버에 저장하지 않음. 왼쪽 가운데 \"개발 도구\"로 돌아옴")
                    }

                    Section {
                        Picker("문장 길이", selection: $model.feelingLength) {
                            ForEach(FeelingSentenceLength.allCases) { length in
                                Text(length.title).tag(length)
                            }
                        }
                        Button("열기 (기둥 놓기 전)") { model.openFeelingStep(released: false) }
                        Button("열기 (인생문장에 놓음, 감상 칸 보임)") { model.openFeelingStep(released: true) }
                    } header: {
                        Text("울림 장 문장 길이")
                    } footer: {
                        Text("긴 문장의 글자 크기(29·24·20)와 감상 칸 쓰기 모드를 볼 때. 가짜 데이터라 저장하지 않음. 왼쪽 가운데 \"개발 도구\"로 돌아옴")
                    }

                    Section {
                        ForEach(ProtoStart.allCases) { start in
                            Button(start.rawValue) {
                                Task { await model.openPrototype(start) }
                            }
                        }
                        Stepper("문장 \(model.prototypeCount)개", value: $model.prototypeCount, in: 1...5)
                        Toggle("느리게 (영상 찍기용)", isOn: $model.prototypeSlow)
                        Toggle("햅틱", isOn: $model.prototypeHaptics)
                        Toggle("내 최근 문장 쓰기", isOn: $model.prototypeUsesMine)
                    } header: {
                        Text("독서 마침 흐름 시제품")
                    } footer: {
                        Text("서버에 저장하지 않음. 빛 기둥을 끌어올려 울림, 맨 위면 인생문장 순간, 결산은 위로 넘김. 오른쪽 위 X로 닫음")
                    }

                    Section("감상") {
                        Button("최근 문장 \(DevToolsModel.fillCount)개에 감상 채우기") {
                            Task { await model.fillFeelings() }
                        }
                        Button("감상 모두 지우기", role: .destructive) { isConfirmingClear = true }
                    }
                }
                .disabled(model.isWorking)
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
