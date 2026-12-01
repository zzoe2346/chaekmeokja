import DesignSystem
import SwiftUI

/// 고치기 시트의 칸 아래 줄: 왼쪽 오류 문구, 오른쪽 글자 수. 문장·책·해보기 고치기 시트가 같이 쓴다.
struct EditFieldFooter: View {
    let error: String?
    let counter: String?
    let isOverLimit: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let error {
                Text(error).foregroundStyle(DSColor.warning)
            }
            Spacer(minLength: DSSpacing.s2)
            if let counter {
                Text(counter)
                    .monospacedDigit()
                    .foregroundStyle(isOverLimit ? DSColor.warning : DSColor.inkTertiary)
            }
        }
        .dsTextStyle(.note)
    }
}
