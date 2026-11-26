import DesignSystem
import SwiftUI

/// 오픈소스 라이선스(S17 도움말). 앱에 넣은 글꼴의 라이선스 고지를 보여 준다.
struct OpenSourceLicensesView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(verbatim: "Noto Serif KR").font(.headline)
                    Text(.settingsLicensesNotoSerifNote)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                Text(DSFont.licenseText ?? "")
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }
        }
        .navigationTitle(String(localized: .settingsOpenSourceLicenses))
        .navigationBarTitleDisplayMode(.inline)
    }
}
