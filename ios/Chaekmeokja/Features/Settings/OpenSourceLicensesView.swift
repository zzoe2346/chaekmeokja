import DesignSystem
import SwiftUI

/// 오픈소스 라이선스(S17 도움말). 앱에 넣은 글꼴의 라이선스 고지를 보여 준다.
struct OpenSourceLicensesView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(verbatim: "Noto Serif KR").dsTextStyle(.itemTitle)
                    Text(.settingsLicensesNotoSerifNote)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                Text(DSFont.licenseText ?? "")
                    .dsTextStyle(.note)
                    .monospaced()
                    .textSelection(.enabled)
            }
        }
        .dsListBackground()
        .navigationTitle(String(localized: .settingsOpenSourceLicenses))
        .navigationBarTitleDisplayMode(.inline)
    }
}
