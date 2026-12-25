import APIClient
import DesignSystem
import ImageIO
import SwiftUI

/// 서랍 화면(시트). 책을 정하지 않고 찍어 둔 묶음 목록. 묶음을 누르면 책을 고르고, 밀어서 버린다.
struct DrawerView: View {
    let model: DrawerModel
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                // 불러오는 중, 실패, 빈 상태, 목록 사이를 흐려지며 바꾼다(문장 탭과 같음).
                .dsPhaseTransition(model.phase, !model.items.isEmpty)
                .navigationTitle(String(localized: .drawerTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                            .accessibilityLabel(String(localized: .commonClose))
                    }
                }
        }
        .sheet(isPresented: $model.isBookPickerPresented, onDismiss: { model.bookPickerDidDismiss() }) {
            if let bookPicker = model.bookPicker {
                BookPickerSheet(model: bookPicker)
            }
        }
        // 버릴 묶음을 `presenting`으로 넘긴다. 알림창이 닫히며 `discardTarget`이 비어도 버튼과 문구는 그 묶음을 쓴다.
        .alert(
            String(localized: .drawerDiscardTitle),
            isPresented: Binding(get: { model.discardTarget != nil }, set: { if !$0 { model.discardTarget = nil } }),
            presenting: model.discardTarget
        ) { item in
            Button(String(localized: .drawerCancel), role: .cancel) {}
            Button(String(localized: .drawerDiscard), role: .destructive) { Task { await model.discard(item) } }
        } message: { item in
            Text(.drawerDiscardMessage(item.photoCount))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .failed, .notFound:
            LoadFailedState(title: String(localized: .drawerLoadFailed)) { Task { await model.load() } }
        case .loaded:
            if model.items.isEmpty {
                // 목록 밖이라도 당겨 새로 고칠 수 있게 스크롤 뷰에 담는다(문장 탭과 같음).
                ScrollView {
                    DSEmptyState(title: String(localized: .drawerEmpty), systemImage: "tray")
                        .containerRelativeFrame(.vertical)
                }
                .refreshable { await model.load() }
            } else {
                list
            }
        }
    }

    private var list: some View {
        List {
            if let message = model.message {
                DSInlineError(message)
            }
            Section {
                ForEach(model.items) { item in
                    Button {
                        model.pickBook(for: item)
                    } label: {
                        row(item)
                    }
                    .buttonStyle(.plain)
                    // `role: .destructive`를 붙이지 않는다. 붙이면 묻기도 전에 목록이 줄을 지웠다가 되돌려 화면이 튄다.
                    .swipeActions(allowsFullSwipe: false) {
                        Button {
                            model.askDiscard(item)
                        } label: {
                            Label {
                                Text(.drawerDiscard)
                            } icon: {
                                Self.discardIcon
                            }
                        }
                        // 그림을 직접 넘기면 다크에서 심볼 이름("휴지통")으로 읽혀서 이름을 붙인다.
                        .accessibilityLabel(String(localized: .drawerDiscard))
                        .tint(DSColor.warning)
                    }
                }
            } footer: {
                Text(.drawerFooter)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            }
        }
        .dsListBackground()
        .refreshable { await model.load() }
    }

    /// 밀기 버튼은 `foregroundStyle`을 무시하고 아이콘을 늘 희게 칠한다. 다크의 밝은 `warning` 위에서도 보이게 색을 입힌 그림을 넘긴다.
    private static var discardIcon: Image {
        let symbol = UIImage(systemName: "trash") ?? UIImage()
        return Image(uiImage: symbol.withTintColor(UIColor(DSColor.onBrand), renderingMode: .alwaysOriginal))
    }

    private func row(_ item: DrawerItem) -> some View {
        HStack(spacing: DSSpacing.s3) {
            PaperStack(photoIds: item.photoIds, loader: appModel.photoLoader, size: 56)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(RelativeDay.text(for: item.capturedAt, now: Date(), timeZone: .current))
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                Text(.drawerPhotoCount(item.photoCount))
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            Spacer(minLength: DSSpacing.s2)
            Text(.drawerPickBook)
                .dsTextStyle(.meta)
                .foregroundStyle(DSColor.action)
            DSChevron()
        }
        .padding(.vertical, DSSpacing.s1)
        .contentShape(.rect)
    }
}

/// 홈의 쌓인 종이. 서랍에 묶음이 있을 때만 보인다. 찾은 문장 수는 쓰지 않는다(표시가 없는 쪽도 있다).
struct DrawerPile: View {
    let model: DrawerModel
    @Environment(AppModel.self) private var appModel

    var body: some View {
        Button {
            model.open()
        } label: {
            HStack(spacing: DSSpacing.s4) {
                PaperStack(photoIds: model.items.first?.photoIds ?? [], loader: appModel.photoLoader, size: 64)
                    .padding(.leading, DSSpacing.s1)
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(.drawerPilePages(model.pageCount))
                        .dsTextStyle(.itemTitle)
                        .foregroundStyle(DSColor.ink)
                    Text(.drawerPileNote)
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                Spacer(minLength: DSSpacing.s2)
                Text(.drawerPileAction)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.onAction)
                    .padding(.horizontal, DSSpacing.s3)
                    .frame(minHeight: DSSize.capsuleHeight)
                    .background(DSColor.action, in: .capsule)
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSColor.surfaceSunken, in: .rect(cornerRadius: DSRadius.lg))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dsPressable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: .drawerPilePages(model.pageCount)))
        .accessibilityHint(String(localized: .drawerPileAction))
        .accessibilityAddTraits(.isButton)
    }
}

/// 비스듬히 쌓인 종이 몇 장. 맨 위 장에 첫 사진을 작게 보인다.
struct PaperStack: View {
    let photoIds: [String]
    let loader: PhotoImageLoader
    let size: CGFloat

    private static let tilts: [Double] = [-7, 5, 0]

    var body: some View {
        ZStack {
            ForEach(Array(Self.tilts.enumerated()), id: \.offset) { index, tilt in
                let isTop = index == Self.tilts.count - 1
                ZStack {
                    DSColor.surface
                    if isTop, let photoId = photoIds.first {
                        PaperThumbnail(photoId: photoId, loader: loader)
                    }
                }
                .frame(width: size * 0.78, height: size)
                .clipShape(.rect(cornerRadius: DSRadius.sm))
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.sm).stroke(DSColor.separator, lineWidth: DSStroke.hairline)
                )
                .rotationEffect(.degrees(tilt))
                .offset(x: CGFloat(index - 1) * 2, y: CGFloat(1 - index) * 2)
            }
        }
        .frame(width: size, height: size + 6)
        .accessibilityHidden(true)
    }
}

private struct PaperThumbnail: View {
    let photoId: String
    let loader: PhotoImageLoader
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        // 그림이 오면 흐려지며 나타난다(`BookCover`와 같다).
        .dsAnimation(value: image != nil)
        .task(id: photoId) {
            guard let data = try? await loader.image(photoId: photoId),
                let source = CGImageSourceCreateWithData(data as CFData, nil)
            else { return }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 200,
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                image = UIImage(cgImage: cgImage)
            }
        }
    }
}
