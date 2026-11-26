#if DEBUG
    import SwiftUI

    /// 디버그 빌드에서만 보이는 컴포넌트 보기. `Components/`의 파일마다 상태별 칸 묶음을 둔다.
    /// 예시 문장은 지어낸 짧은 문장이다.
    public struct ComponentGallery: View {
        /// 컴포넌트 하나의 칸 묶음.
        public struct Section: Identifiable {
            /// 컴포넌트 이름(예: "SelectRow")
            public let component: String
            /// 이 묶음이 보이는 `Components/`의 파일 이름(확장자 없이). 갤러리 검사가 파일마다 묶음이 있는지 본다.
            public let file: String
            public let cells: [Cell]
            public var id: String { component }

            init(component: String, file: String? = nil, cells: [Cell]) {
                self.component = component
                self.file = file ?? component
                self.cells = cells
            }
        }

        /// 상태 하나를 보이는 칸.
        public struct Cell: Identifiable {
            public let title: String
            public let content: AnyView
            public var id: String { title }

            init(_ title: String, @ViewBuilder content: () -> some View) {
                self.title = title
                self.content = AnyView(content())
            }
        }

        /// 컴포넌트 보기의 예시 문장. 지어낸 문장이다.
        public enum Sample {
            public static let short = "질문은 오래 남는다."
            public static let medium = "기록은 기억을 대신하지 않지만, 생각을 다시 시작하게 하는 작은 실마리가 된다."
            /// 90자를 넘어 서재 카드에서 4줄과 "모두 보기"가 보인다.
            public static let long =
                "책을 덮은 뒤에도 마음에 남은 문장을 하루에 한 번 꺼내 보면, 처음 읽을 때는 보이지 않던 뜻이 천천히 드러나고, "
                + "그 뜻이 다음 날의 작은 행동으로 이어지며, 그렇게 쌓인 하루들이 조금씩 나를 바꾼다."
            public static let source = "지어낸 책 132쪽"
        }

        public static var sections: [Section] {
            [
                Section(
                    component: "Button",
                    file: "DSButton",
                    cells: [
                        Cell("주요") { Button("저장") {}.dsPrimary() },
                        Cell("주요 가로 채움") { Button("시작하기") {}.dsPrimary(fullWidth: true) },
                        Cell("보조") { Button("이전") {}.dsSecondary() },
                        Cell("글자") { Button("건너뛰기") {}.dsText() },
                        Cell("유리") { Button("닫기") {}.dsGlass() },
                        Cell("강조 유리") { Button("촬영") {}.dsGlass(prominent: true) },
                        Cell("강조 유리, 비활성") { Button("촬영") {}.dsGlass(prominent: true).disabled(true) },
                    ]
                ),
                Section(
                    component: "Color",
                    file: "DSColor",
                    cells: [
                        Cell("카메라 바탕과 글자") {
                            ColorSwatchRow(colors: [
                                DSColor.camera, DSColor.onCamera, DSColor.onCameraSecondary, DSColor.onCameraTertiary,
                            ])
                        },
                        Cell("카메라 덮개") {
                            ColorSwatchRow(colors: [
                                DSColor.cameraScrimLight, DSColor.cameraScrim, DSColor.cameraScrimHeavy,
                            ])
                        },
                        Cell("형광펜") { ColorSwatchRow(colors: [DSColor.highlighter, DSColor.highlighterTip]) },
                        Cell("앱 에셋") { ColorSwatchRow(colors: [DSColor.launchBackground, DSColor.logoBackground]) },
                    ]
                ),
                Section(
                    component: "StatusChip",
                    cells: [
                        Cell("읽는 중") { StatusChip("읽는 중") },
                        Cell("1장 보기") { StatusChip("1장 보기") },
                    ]
                ),
                Section(
                    component: "SentenceCard",
                    cells: [
                        Cell("짧은 문장") {
                            SentenceCard(
                                header: "오늘의 복습 문장", text: Sample.short, source: Sample.source, timeText: "3일 전",
                                placement: .library)
                        },
                        Cell("중간 문장") {
                            SentenceCard(
                                text: Sample.medium, source: Sample.source, timeText: "3일 전", placement: .library)
                        },
                        Cell("긴 문장, 서재 카드") {
                            SentenceCard(
                                text: Sample.long, source: Sample.source, timeText: "3일 전", placement: .library)
                        },
                        Cell("긴 문장, 단독 화면") {
                            SentenceCard(
                                text: Sample.long, source: Sample.source, timeText: "3일 전에 먹음", placement: .standalone)
                        },
                    ]
                ),
                Section(
                    component: "SelectRow",
                    cells: [
                        Cell("선택됨") { SelectRow(sentences: ["질문은 답보다 오래 남는다."], isSelected: true, onToggle: {}) },
                        Cell("선택 안 됨") {
                            SelectRow(sentences: ["기록이 생각의 지도가 된다."], isSelected: false, onToggle: {})
                        },
                        Cell("2문장 묶음") {
                            SelectRow(
                                sentences: ["기록은 기억을 대신하지 않는다.", "기록은 생각을 다시 시작하게 한다."], isSelected: true,
                                onToggle: {})
                        },
                    ]
                ),
                Section(
                    component: "PhotoCell",
                    cells: [
                        Cell("쪽 있음") { PhotoCell(thumbnail: nil, page: 132, order: 1, hint: "탭하면 원본 보기") },
                        Cell("쪽 모름") { PhotoCell(thumbnail: nil, page: nil, order: 2, hint: "탭해서 원본 보기, 쪽수 고치기") },
                    ]
                ),
                Section(
                    component: "ProgressBanner",
                    cells: [
                        Cell("처리 중") { ProgressBanner(done: 2, total: 3) },
                        Cell("모두 끝남(보이지 않음)") { ProgressBanner(done: 3, total: 3) },
                    ]
                ),
                Section(
                    component: "ActionCard",
                    cells: [
                        Cell("고름") {
                            ActionCard(phrase: "하루 10분 쓰기", sourceSentence: "기록은 생각을 다시 시작하게 한다.", isSelected: true)
                        },
                        Cell("안 고름") {
                            ActionCard(phrase: "자기 전에 질문 하나 적기", sourceSentence: "질문은 답보다 오래 남는다.", isSelected: false)
                        },
                        Cell("목록용") {
                            ActionCard(phrase: "하루 10분 쓰기", sourceSentence: "기록은 생각을 다시 시작하게 한다.", isSelected: nil)
                        },
                    ]
                ),
                Section(
                    component: "WarningCard",
                    cells: [
                        Cell("흐린 사진") { WarningCard(kind: .blurry, onPrimary: {}, onSecondary: { _ in }) },
                        Cell("인식 실패") { WarningCard(kind: .unreadable, onPrimary: {}, onSecondary: { _ in }) },
                    ]
                ),
                Section(
                    component: "BookCover",
                    cells: [
                        Cell("짧은 제목") { BookCover(title: "데미안", paletteIndex: 0) },
                        Cell("긴 제목") { BookCover(title: "아주 작은 습관의 힘", paletteIndex: 3) },
                    ]
                ),
                Section(
                    component: "DSCheckMark",
                    cells: [
                        Cell("켬") { DSCheckMark(isOn: true) },
                        Cell("끔") { DSCheckMark(isOn: false) },
                    ]
                ),
                Section(
                    component: "DSPartAction",
                    cells: [
                        Cell("누를 수 있음") { PartActionSample(action: DSPartAction(title: "모두 보기", perform: {})) },
                        Cell("끔") {
                            PartActionSample(action: DSPartAction(title: "직접 입력", isEnabled: false, perform: {}))
                        },
                    ]
                ),
                Section(
                    component: "DSToast",
                    cells: [
                        Cell("글만") { DSToast("저장했어요") },
                        Cell("버튼 있음") { DSToast("해보기를 지웠어요") { Button("실행 취소") {}.dsText() } },
                    ]
                ),
                Section(
                    component: "DSEmptyState",
                    file: "DSStateViews",
                    cells: [
                        Cell("제목과 설명") {
                            DSEmptyState(
                                title: "아직 해볼 것이 없어요", detail: "독서를 마치면 해볼 것을 골라요",
                                systemImage: "checklist")
                        },
                        Cell("다음 할 일 버튼") {
                            DSEmptyState(title: "아직 남긴 문장이 없어요", systemImage: "quote.opening") {
                                Button("서재로 가기") {}.dsSecondary()
                            }
                        },
                    ]
                ),
                Section(
                    component: "DSErrorState",
                    file: "DSStateViews",
                    cells: [
                        Cell("다시 해 보기") {
                            DSErrorState(title: "서재를 불러오지 못했어요", message: "잠시 뒤에 다시 해 주세요", retryTitle: "다시 해 보기") {}
                        },
                        Cell("보조 버튼 있음") {
                            DSErrorState(
                                title: "문장을 불러오지 못했어요", message: "잠시 뒤에 다시 해 주세요", retryTitle: "다시 해 보기",
                                secondary: DSPartAction(title: "확인") {}
                            ) {}
                        },
                    ]
                ),
                Section(
                    component: "DSLoadingState",
                    file: "DSStateViews",
                    cells: [
                        Cell("불러오는 중") { DSLoadingState().frame(height: 80) }
                    ]
                ),
                Section(
                    component: "SentenceText",
                    cells: [
                        Cell("큰 문장") { SentenceText(Sample.short, style: .quoteHero, color: .ink) },
                        Cell("문장, 3줄까지") {
                            SentenceText(Sample.long, style: .sentence, color: .ink, lineLimit: 3)
                        },
                        Cell("흐린 문장") { SentenceText(Sample.medium, style: .sentenceMuted, color: .inkSecondary) },
                    ]
                ),
            ]
        }

        @State private var colorScheme: ColorScheme?
        @State private var largestText = false

        public init() {}

        public var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s6) {
                    ForEach(Self.sections) { section in
                        VStack(alignment: .leading, spacing: DSSpacing.s2) {
                            Text(section.component)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(DSColor.ink)
                            ForEach(section.cells) { cell in
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    Text(cell.title)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(DSColor.inkSecondary)
                                    cell.content
                                }
                            }
                        }
                    }
                }
                .padding(DSSpacing.s4)
            }
            .background(DSColor.bg)
            .navigationTitle("컴포넌트 보기")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("보기 설정", systemImage: "slider.horizontal.3") {
                        Picker("화면 모드", selection: $colorScheme) {
                            Text("시스템").tag(ColorScheme?.none)
                            Text("라이트").tag(ColorScheme?.some(.light))
                            Text("다크").tag(ColorScheme?.some(.dark))
                        }
                        Toggle("가장 큰 글자", isOn: $largestText)
                    }
                }
            }
            .preferredColorScheme(colorScheme)
            .dynamicTypeSize(largestText ? .accessibility5 ... .accessibility5 : .xSmall ... .accessibility5)
        }
    }

    /// 색 토큰 견본. 반투명 색이 보이게 체크 무늬 대신 surface와 ink 바탕을 반씩 깐다.
    private struct ColorSwatchRow: View {
        let colors: [Color]

        var body: some View {
            HStack(spacing: DSSpacing.s2) {
                ForEach(colors.indices, id: \.self) { index in
                    HStack(spacing: 0) {
                        DSColor.surface
                        DSColor.ink
                    }
                    .overlay(colors[index])
                    .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                    .clipShape(.rect(cornerRadius: DSRadius.sm))
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.sm).stroke(
                            DSColor.separator, lineWidth: DSStroke.hairline))
                }
            }
        }
    }

    /// `DSPartAction`은 뷰가 아니라 누를 곳 값이다. 쓰는 컴포넌트처럼 글자 버튼으로 그린다.
    private struct PartActionSample: View {
        let action: DSPartAction

        var body: some View {
            Button(action.title, action: action.perform)
                .dsText()
                .disabled(!action.isEnabled)
        }
    }

    #Preview {
        NavigationStack { ComponentGallery() }
    }
#endif
