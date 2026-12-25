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

            /// 컴포넌트 문구 견본. 앱은 카탈로그 키로 넘긴다.
            static let selectRow = SelectRow.Copy(
                selected: "선택됨", unselected: "선택 안 됨", bundleLabel: "2문장 묶음", split: "나누기")
            static let blurry = WarningCard.Copy(
                title: "흐리게 찍혔어요", message: "다시 찍을까요?", primaryTitle: "다시 찍기", secondaryTitles: [.useAsIs: "그대로 쓰기"])
            static let unreadable = WarningCard.Copy(
                title: "글자를 잘 읽지 못했어요", message: "사진이 흐려서 문장을 읽지 못했어요. 어떻게 할까요?",
                primaryTitle: "다시 찍기", secondaryTitles: [.typeManually: "직접 입력하기", .skip: "건너뛰기"])
            static let showAll = "모두 보기"
            static let disclosure = DSDisclosureRow.Copy(expanded: "펼침", collapsed: "접힘")
            static let levels = [
                DSStarRating.Level(name: "스쳐 감", meaning: "읽고 지나감"),
                DSStarRating.Level(name: "머묾", meaning: "잠깐 멈춰 다시 읽음"),
                DSStarRating.Level(name: "스며듦", meaning: "생각이 조금 바뀜"),
                DSStarRating.Level(name: "새겨짐", meaning: "오래 기억하고 싶음"),
                DSStarRating.Level(name: "인생문장", meaning: "평생 가져갈 문장"),
            ]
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
                        Cell("캡슐") { Button("설정 열기", systemImage: "gearshape") {}.dsCapsule() },
                        Cell("꽉 찬 캡슐") { Button("이 책으로 독서 시작", systemImage: "book.fill") {}.dsCapsule(.filled) },
                        Cell("캡슐, 비활성") {
                            Button("다시 시도", systemImage: "arrow.clockwise") {}.dsCapsule().disabled(true)
                        },
                    ]
                ),
                Section(
                    component: "DSBusyLabel",
                    file: "DSButton",
                    cells: [
                        Cell("주요, 처리 중") {
                            Button {
                            } label: {
                                DSBusyLabel("추가하고 독서 시작", isBusy: true)
                            }
                            .dsPrimary(fullWidth: true).disabled(true)
                        },
                        Cell("주요, 쉼") {
                            Button {
                            } label: {
                                DSBusyLabel("추가하고 독서 시작", isBusy: false)
                            }
                            .dsPrimary(fullWidth: true)
                        },
                    ]
                ),
                Section(
                    component: "DSBusyIcon",
                    file: "DSButton",
                    cells: [
                        Cell("아이콘 버튼, 처리 중") {
                            Button {
                            } label: {
                                Label {
                                    Text(verbatim: "이 책으로 독서 시작")
                                } icon: {
                                    DSBusyIcon(systemName: "book.fill", isBusy: true, spinnerTint: DSColor.onBrand)
                                }
                            }
                            .dsPrimary(fullWidth: false)
                        },
                        Cell("아이콘 버튼, 쉼") {
                            Button {
                            } label: {
                                Label {
                                    Text(verbatim: "이 책으로 독서 시작")
                                } icon: {
                                    DSBusyIcon(systemName: "book.fill", isBusy: false, spinnerTint: DSColor.onBrand)
                                }
                            }
                            .dsPrimary(fullWidth: false)
                        },
                    ]
                ),
                Section(
                    component: "DSBusyText",
                    file: "DSButton",
                    cells: [
                        Cell("짧은 캡슐, 처리 중") {
                            Button {
                            } label: {
                                DSBusyText("검색", isBusy: true)
                            }
                            .dsCapsule()
                        },
                        Cell("짧은 캡슐, 쉼") {
                            Button {
                            } label: {
                                DSBusyText("검색", isBusy: false)
                            }
                            .dsCapsule()
                        },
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
                        Cell("앱 에셋") { ColorSwatchRow(colors: [DSColor.launchBackground]) },
                        Cell("책 색 위 글자와 칩") {
                            ColorSwatchRow(colors: [DSColor.onBook, DSColor.onBookSecondary, DSColor.onBookFill])
                        },
                    ]
                ),
                Section(
                    component: "StatusChip",
                    cells: [
                        Cell("읽는 중") { StatusChip("읽는 중") },
                        Cell("1장 보기") { StatusChip("사진 1장 보기") },
                        Cell("다 읽음") { StatusChip("다 읽음", tone: .muted) },
                        Cell("마치기만 남음") { StatusChip("마치기만 남음", tone: .warn) },
                    ]
                ),
                Section(
                    component: "DSAIBadge",
                    cells: [
                        Cell("추천") { DSAIBadge(label: "추천") },
                        Cell("제안") { DSAIBadge(label: "제안") },
                    ]
                ),
                Section(
                    component: "BookTintHeader",
                    cells: [
                        Cell("읽는 중") {
                            BookTintHeader(
                                title: "지어낸 책", author: "지어낸 저자", paletteIndex: 4, status: StatusChip("읽는 중"))
                        },
                        Cell("다 읽음, 저자 없음") {
                            BookTintHeader(
                                title: "오래 남는 문장", author: nil, paletteIndex: 1,
                                status: StatusChip("다 읽음", tone: .muted))
                        },
                        Cell("칩 메뉴") {
                            BookTintHeader(
                                title: "지어낸 책", author: "지어낸 저자", paletteIndex: 2, status: StatusChip("읽는 중")
                            ) {
                                Button("읽는 중", systemImage: "checkmark") {}
                                Button("다 읽음") {}
                            }
                        },
                    ]
                ),
                Section(
                    component: "SentenceCard",
                    cells: [
                        Cell("짧은 문장") {
                            SentenceCard(
                                header: "오늘의 복습 문장", text: Sample.short, source: Sample.source, timeText: "3일 전",
                                placement: .library, showAllTitle: Sample.showAll)
                        },
                        Cell("중간 문장") {
                            SentenceCard(
                                text: Sample.medium, source: Sample.source, timeText: "3일 전", placement: .library,
                                showAllTitle: Sample.showAll)
                        },
                        Cell("긴 문장, 서재 카드") {
                            SentenceCard(
                                text: Sample.long, source: Sample.source, timeText: "3일 전", placement: .library,
                                showAllTitle: Sample.showAll)
                        },
                        Cell("긴 문장, 단독 화면") {
                            SentenceCard(
                                text: Sample.long, source: Sample.source, timeText: "3일 전", placement: .standalone,
                                showAllTitle: Sample.showAll)
                        },
                        Cell("내 문장 목록") {
                            SentenceCard(
                                text: Sample.medium, source: Sample.source, timeText: "11월 5일", placement: .list,
                                showAllTitle: nil)
                        },
                        Cell("단독 화면, 따옴표 끔") {
                            SentenceCard(
                                text: Sample.short, source: nil, timeText: "", placement: .standalone,
                                showAllTitle: nil, quoted: false)
                        },
                    ]
                ),
                Section(
                    component: "DSSectionHeader",
                    file: "DSSectionHeader",
                    cells: [
                        Cell("서재 소제목") { DSSectionHeader("오늘의 문장") },
                        Cell("개수 소제목") { DSSectionHeader("해볼 것 3개") },
                    ]
                ),
                Section(
                    component: "TodaySentenceCard",
                    cells: [
                        Cell("짧은 문장") {
                            TodaySentenceCard(
                                text: Sample.short, source: Sample.source,
                                accessibilityLabel: "오늘의 문장", accessibilityHint: "", action: {})
                        },
                        Cell("긴 문장") {
                            TodaySentenceCard(
                                title: "오늘의 문장", text: Sample.long, source: Sample.source,
                                accessibilityLabel: "오늘의 문장", accessibilityHint: "", action: {})
                        },
                        Cell("책 색, 울림, 감상") {
                            TodaySentenceCard(
                                title: "오늘의 문장", text: Sample.short, source: Sample.source, dateText: "10월 24일",
                                book: .init(title: "책", paletteIndex: 2),
                                feeling: .init(rating: 4, levelName: "새겨짐"), note: "다시 읽고 싶은 말",
                                accessibilityLabel: "오늘의 문장", accessibilityHint: "", action: {})
                        },
                    ]
                ),
                Section(
                    component: "FeelingLine",
                    cells: [
                        Cell("새겨짐") { FeelingLine(.init(rating: 4, levelName: "새겨짐")) },
                        Cell("인생문장") { FeelingLine(.init(rating: 5, levelName: "인생문장")) },
                    ]
                ),
                Section(
                    component: "DSFlowLayout",
                    cells: [
                        Cell("줄 넘김") {
                            DSFlowLayout(spacing: DSSpacing.s2) {
                                ForEach(["첫 번째", "두 번째 조각", "세 번째", "네 번째 조각", "다섯"], id: \.self) { word in
                                    Text(word).dsTextStyle(.meta)
                                }
                            }
                        }
                    ]
                ),
                Section(
                    component: "DSStarRating",
                    cells: [
                        Cell("안 고름") {
                            DSStarRating(levels: Sample.levels, selection: nil, accessibilityLabel: "울림") { _ in }
                        },
                        Cell("스며듦") {
                            DSStarRating(levels: Sample.levels, selection: 3, accessibilityLabel: "울림") { _ in }
                        },
                        Cell("인생문장") {
                            DSStarRating(levels: Sample.levels, selection: 5, accessibilityLabel: "울림") { _ in }
                        },
                    ]
                ),
                Section(
                    component: "SelectRow",
                    cells: [
                        Cell("선택됨") {
                            SelectRow(
                                sentences: ["질문은 답보다 오래 남는다."], isSelected: true, copy: Sample.selectRow, onToggle: {})
                        },
                        Cell("선택 안 됨") {
                            SelectRow(
                                sentences: ["기록이 생각의 지도가 된다."], isSelected: false, copy: Sample.selectRow, onToggle: {})
                        },
                        Cell("꼬리표") {
                            SelectRow(
                                sentences: ["기록이 생각의 지도가 된다."], isSelected: false,
                                copy: SelectRow.Copy(
                                    selected: "선택됨", unselected: "선택 안 됨", bundleLabel: nil, split: "나누기", tag: "추천"),
                                onToggle: {})
                        },
                        Cell("2문장 묶음") {
                            SelectRow(
                                sentences: ["기록은 기억을 대신하지 않는다.", "기록은 생각을 다시 시작하게 한다."], isSelected: true,
                                copy: Sample.selectRow, onToggle: {})
                        },
                        Cell("2문장 묶음, 안 고름") {
                            SelectRow(
                                sentences: ["기록은 기억을 대신하지 않는다.", "기록은 생각을 다시 시작하게 한다."], isSelected: false,
                                copy: Sample.selectRow, onToggle: {})
                        },
                    ]
                ),
                Section(
                    component: "PhotoCell",
                    cells: [
                        Cell("쪽 있음") {
                            PhotoCell(thumbnail: nil, pageText: "132쪽", orderText: "1번째 사진", hint: "원본 보기")
                        },
                        Cell("쪽 모름") {
                            PhotoCell(
                                thumbnail: nil, pageText: "쪽 모름", orderText: "2번째 사진", hint: "원본 보기, 쪽수 고치기")
                        },
                    ]
                ),
                Section(
                    component: "PhotoStrip",
                    cells: [
                        Cell("상태 넷, 지금 사진 2번째") {
                            PhotoStrip(
                                items: [
                                    PhotoStripItem(
                                        id: "1", status: .done, isCurrent: false, accessibilityLabel: "1번째 사진, 다 읽음"),
                                    PhotoStripItem(
                                        id: "2", status: .done, isCurrent: true, accessibilityLabel: "2번째 사진, 다 읽음"),
                                    .init(
                                        id: "3", status: .unreadable, isCurrent: false,
                                        accessibilityLabel: "3번째 사진, 못 읽음"),
                                    .init(
                                        id: "4", status: .reading, isCurrent: false, accessibilityLabel: "4번째 사진, 읽는 중"),
                                    PhotoStripItem(
                                        id: "5", status: .uploading, isCurrent: false, isEnabled: false,
                                        accessibilityLabel: "5번째 사진, 올리는 중"),
                                ],
                                onSelect: { _ in },
                                thumbnail: { item in
                                    item.status == .uploading ? Color.clear : DSColor.separator
                                }
                            )
                        }
                    ]
                ),
                Section(
                    component: "PagePreview",
                    cells: [
                        Cell("기본") {
                            PagePreview(accessibilityLabel: "원본 보기", onTap: {}) { DSColor.separator }
                        },
                        Cell("못 읽음(흐림)") {
                            PagePreview(style: .blurred, accessibilityLabel: "원본 보기", onTap: {}) {
                                Image(systemName: "doc.text").resizable().scaledToFit().padding(DSSpacing.s8)
                            }
                        },
                    ]
                ),
                Section(
                    component: "WarningCard",
                    cells: [
                        Cell("흐린 사진") {
                            WarningCard(kind: .blurry, copy: Sample.blurry, onPrimary: {}, onSecondary: { _ in })
                        },
                        Cell("인식 실패") {
                            WarningCard(
                                kind: .unreadable, copy: Sample.unreadable, onPrimary: {}, onSecondary: { _ in })
                        },
                        Cell("경고 상자") {
                            DSWarningBox {
                                Text("제안을 만들지 못했어요").font(.headline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        },
                        Cell("경고 띠") {
                            DSWarningBox(size: .compact) {
                                Text("저장하지 못했어요").font(.subheadline).frame(maxWidth: .infinity)
                            }
                        },
                    ]
                ),
                Section(
                    component: "DSIconTile",
                    cells: [
                        Cell("큰 판") {
                            DSIconTile(size: 72) {
                                Image(systemName: "arrow.down.to.line").font(.largeTitle.weight(.semibold))
                            }
                        },
                        Cell("작은 판") {
                            DSIconTile(size: 56) { Image(systemName: "bell").font(.title) }
                        },
                    ]
                ),
                Section(
                    component: "BookCover",
                    cells: [
                        Cell("짧은 제목") { BookCover(title: "데미안", paletteIndex: 0) },
                        Cell("긴 제목") { BookCover(title: "아주 작은 습관의 힘", paletteIndex: 3) },
                        Cell("작은 표지(.s)") { BookCover(.s, title: "데미안", paletteIndex: 1) },
                        Cell("독서 중(.m)") { BookCover(.m, title: "아주 작은 습관의 힘", paletteIndex: 3) },
                        Cell("홈 히어로(.xl)") {
                            BookCover(.xl, title: "데미안", paletteIndex: 0).dsShadow(DSShadow.cover)
                        },
                    ]
                ),
                Section(
                    component: "DSCardTitle",
                    cells: [
                        Cell("카드 안 소제목") {
                            VStack(alignment: .leading, spacing: 8) {
                                DSCardTitle("이어서 하기")
                                Text("되짚어 보기").dsTextStyle(.itemTitle)
                            }
                            .padding(16)
                            .frame(width: 240)
                            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
                        }
                    ]
                ),
                Section(
                    component: "AppWordmark",
                    cells: [
                        Cell("앱 이름 900") { AppWordmark("인생문장") }
                    ]
                ),
                Section(
                    component: "BookShelfPlank",
                    cells: [
                        Cell("표지 줄과 선반") {
                            VStack(spacing: 0) {
                                HStack(alignment: .bottom, spacing: 16) {
                                    BookCover(title: "데미안", paletteIndex: 0).dsShadow(DSShadow.shelfBook)
                                    BookCover(title: "소년이 온다", paletteIndex: 2).dsShadow(DSShadow.shelfBook)
                                }
                                .padding(.horizontal, 6)
                                BookShelfPlank()
                            }
                            .frame(width: 240)
                        }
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
                        Cell("실행 취소와 저절로 닫기") { ToastSample() },
                    ]
                ),
                Section(
                    component: "DSNotice",
                    cells: [
                        Cell("글만") { DSNotice("저장했어요") },
                        Cell("아이콘") { DSNotice("서랍에 넣었어요", systemImage: "tray.and.arrow.down") },
                        Cell("실패") {
                            DSNotice("설정을 바꾸지 못했어요", systemImage: DSNoticeTone.failure.defaultSystemImage)
                        },
                    ]
                ),
                Section(
                    component: "DSBottomBar",
                    cells: [
                        Cell("주요 버튼") { DSBottomBar { Button("다음") {}.dsPrimary(fullWidth: true) } },
                        Cell("안내 글과 글자 버튼") {
                            DSBottomBar {
                                DSBottomBarNote("문장을 하나 이상 고르면 마칠 수 있어요")
                                Button("마치기") {}.dsPrimary(fullWidth: true).disabled(true)
                                Button("건너뛰기") {}.dsText()
                            }
                        },
                    ]
                ),
                Section(
                    component: "SentenceRow",
                    cells: [
                        Cell("출처와 날짜") { SentenceRow(text: Sample.medium, source: Sample.source, timeText: "11월 8일") },
                        Cell("긴 문장, 3줄까지") { SentenceRow(text: Sample.long, source: Sample.source) },
                        Cell("자르지 않음") { SentenceRow(text: Sample.long, source: nil, lineLimit: nil) },
                    ]
                ),
                Section(
                    component: "DSStepIndicator",
                    cells: [
                        Cell("첫 단계") { DSStepIndicator(current: 0, total: 3) },
                        Cell("가운데 단계") { DSStepIndicator(current: 1, total: 3) },
                        Cell("마지막 단계") { DSStepIndicator(current: 2, total: 3) },
                    ]
                ),
                Section(
                    component: "DSPromptSheet",
                    cells: [
                        Cell("닫기와 단계") {
                            DSPromptSheet(close: .init(label: "닫기") {}, step: .init(current: 0, total: 2)) {
                                Text("알림을 받을까요?").dsTextStyle(.screenTitle)
                                Text("정한 시각에 오늘의 문장을 보내요").dsTextStyle(.body)
                            } bar: {
                                Button("알림 받기") {}.dsPrimary(fullWidth: true)
                                Button("나중에") {}.dsText()
                            }
                            .frame(height: 320)
                            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.xl))
                        }
                    ]
                ),
                Section(
                    component: "DSDisclosureRow",
                    cells: [
                        Cell("접힘") {
                            DSDisclosureRow("해본 것", count: "3", isExpanded: false, copy: Sample.disclosure) {}
                        },
                        Cell("펼침") {
                            DSDisclosureRow("해본 것", count: "3", isExpanded: true, copy: Sample.disclosure) {}
                        },
                        Cell("다른 화면으로 가는 줄") { DSNavRow { Text("알림 시각") } },
                        Cell("목록 끝 더 보기") {
                            DSDisclosureRow("기록 3개 더 보기", isExpanded: false, copy: Sample.disclosure) {}
                        },
                        Cell("목록 끝 접기") { DSDisclosureRow("접기", isExpanded: true, copy: Sample.disclosure) {} },
                    ]
                ),
                Section(
                    component: "DSInlineError",
                    cells: [
                        Cell("입력 칸 아래") { DSInlineError("저장하지 못했어요. 다시 해 주세요") },
                        Cell("버튼 위, 가운데") { DSInlineError("로그인하지 못했어요", alignment: .center) },
                        Cell("생기고 없어짐") { ErrorHostSample() },
                    ]
                ),
                Section(
                    component: "DSAlert",
                    cells: [
                        Cell("가운데 알림창") { AlertSample() },
                        Cell("누른 버튼에서 펼침") { CloseConfirmSample() },
                    ]
                ),
                Section(
                    component: "DSTextStyle",
                    cells: DSTextStyle.allCases.map { style in
                        Cell(style.title) { Text("책에 표시한 문장 2026").dsTextStyle(style) }
                    }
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
                    component: "DSLoadingRow",
                    file: "DSStateViews",
                    cells: [
                        Cell("카드 안 기다림 줄") { DSLoadingRow("문장을 찾고 있어요") }
                    ]
                ),
                Section(
                    component: "DSLoadingMoreRow",
                    file: "DSStateViews",
                    cells: [
                        Cell("목록 끝 이어 받기") { DSLoadingMoreRow() }
                    ]
                ),
                Section(
                    component: "DSMotion",
                    cells: [
                        Cell("누름 반응 카드") {
                            Button {
                            } label: {
                                SentenceText(Sample.short, style: .sentence, color: .ink)
                                    .padding(DSSpacing.s3)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
                            }
                            .dsPressable()
                        }
                    ]
                ),
                Section(
                    component: ".tabTitle",
                    file: "DSTabTitle",
                    cells: [
                        Cell("서재") { DSTabTitleText(title: "서재") },
                        Cell("내 문장") { DSTabTitleText(title: "내 문장") },
                        Cell("해보기") { DSTabTitleText(title: "해보기") },
                    ]
                ),
                Section(
                    component: "DSCoachMark",
                    cells: [
                        Cell("안내 카드") {
                            DSCoachTip(
                                step: "1 / 6", title: "밑줄 친 문장을 찾아 두었어요",
                                message: "표시한 문장은 미리 골라져 있어요. 카드를 눌러 보세요.", skipTitle: "건너뛰기"
                            ) { EmptyView() }
                        },
                        Cell("버튼 있는 카드") {
                            DSCoachTip(
                                title: "바로 찍을 땐 여기서", message: "독서를 시작하지 않아도 좋은 문장이 있는 쪽을 바로 찍을 수 있어요.",
                                skipTitle: "건너뛰기"
                            ) {
                                Button("알겠어요") {}.dsPrimary()
                            }
                        },
                        Cell("비춘 자리") {
                            DSCoachMark(hole: nil) { DSCoachTip(title: "가운데 카드") { EmptyView() } }
                                .frame(height: 200)
                        },
                        Cell("넘기기 화살표") {
                            DSSwipeUpArrow()
                        },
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

    /// 버튼을 누르면 오류 줄이 생기고 없어진다.
    private struct ErrorHostSample: View {
        @State private var message: String?

        var body: some View {
            DSErrorHost(message, alignment: .center) { error in
                VStack(spacing: DSSpacing.s2) {
                    error
                    Button("저장") { message = message == nil ? "저장하지 못했어요. 다시 해 주세요" : nil }
                        .dsPrimary()
                }
            }
        }
    }

    /// 대상이 있는 알림창. 닫히는 동안 "사진 3장"이 바뀌지 않는다.
    private struct AlertSample: View {
        @State private var photoCount: Int?

        var body: some View {
            Button("버리기") { photoCount = 3 }
                .dsSecondary()
                .dsAlert(
                    item: photoCount, title: { _ in "버릴까요?" }, message: { "사진 \($0)장이 지워져요" },
                    onDismiss: { photoCount = nil },
                    buttons: [.cancel("취소"), .destructive("버리기") { _ in }])
        }
    }

    private struct CloseConfirmSample: View {
        @State private var isPresented = false

        var body: some View {
            Button("취소") { isPresented = true }
                .dsText()
                .dsCloseConfirm(
                    "쓰던 글을 버릴까요?", isPresented: $isPresented,
                    buttons: [.destructive("버리기") { _ in }, .cancel("계속 쓰기")])
        }
    }

    /// 띠를 띄우는 동작 견본. 실행 취소를 누르거나 4초가 지나면 닫히고, 다시 띄우기로 되살린다.
    private struct ToastSample: View {
        @State private var text: String? = "해보기를 지웠어요"

        var body: some View {
            Button("다시 띄우기") { text = "해보기를 지웠어요" }
                .dsText()
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .top)
                .dsToast(text, undo: DSToastUndo(label: "실행 취소") {}) { text = nil }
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
