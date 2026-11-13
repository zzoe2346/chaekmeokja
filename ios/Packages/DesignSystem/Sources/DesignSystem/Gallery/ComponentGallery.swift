#if DEBUG
    import SwiftUI

    /// 디버그 빌드에서만 보이는 컴포넌트 보기. 8종을 상태별 칸으로 보인다.
    /// 예시 문장은 지어낸 짧은 문장이다.
    public struct ComponentGallery: View {
        /// 컴포넌트 하나의 칸 묶음.
        public struct Section: Identifiable {
            /// 컴포넌트 이름(예: "SelectRow")
            public let component: String
            public let cells: [Cell]
            public var id: String { component }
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
                    component: "StatusChip",
                    cells: [
                        Cell("읽는 중") { StatusChip("읽는 중") },
                        Cell("1장 남음") { StatusChip("1장 남음") },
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

    #Preview {
        NavigationStack { ComponentGallery() }
    }
#endif
