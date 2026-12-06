#if DEBUG
    import DesignSystem
    import SwiftUI
    import UIKit

    /// 개발 도구의 결산 공유 시안 미리보기(Debug 빌드만). 고른 가짜 결산 조건으로 시안 하나를 영상과 같은 시간표로
    /// 되풀이 재생한다. 영상은 만들지 않는다(만들기와 공유는 "공유 시트 열기").
    struct FinishShareStylePreview: View {
        let style: FinishShareStyle
        let data: FinishShareData
        let cover: UIImage?

        var body: some View {
            VStack(spacing: DSSpacing.s3) {
                FinishShareLoop(card: FinishShareCard(style: style, data: data), cover: cover)
                    .clipShape(.rect(cornerRadius: DSRadius.lg))
                    .dsShadow(DSShadow.cover)
                Text("\(FinishSharePolicy.duration(style).formatted())초 되풀이, 1080×1920 영상과 같은 판")
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .padding(DSSpacing.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.bg)
            .navigationTitle("\(style.rawValue) \(style.title)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
#endif
