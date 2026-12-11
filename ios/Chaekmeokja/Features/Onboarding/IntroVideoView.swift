import AVKit
import DesignSystem
import SwiftUI

/// 찍는 영상(온보딩 Video 보드). 여러 책을 찍는 장면을 이어 붙인 세로 영상.
///
/// 영상 파일은 앱 번들의 `OnboardingIntro.mp4`(`Resources/OnboardingIntro.mp4`). 없으면 어두운 자리 그림과
/// 진행 막대만 보이고 `placeholderSeconds` 뒤 넘어간다. 영상이 있으면 끝날 때 넘어간다.
struct IntroVideoView: View {
    /// 영상 파일 이름(확장자 없이). 이 이름으로 `Resources/`에 넣으면 동기화 폴더라 번들에 들어간다.
    static let resourceName = "OnboardingIntro"
    /// 영상 파일이 없을 때 넘어가기까지.
    static let placeholderSeconds: Double = 6

    let onFinish: () -> Void

    @State private var player: AVPlayer?
    @State private var duration: Double = Self.placeholderSeconds
    @State private var started = Date.now
    @State private var finished = false

    var body: some View {
        ZStack {
            DSColor.camera.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .disabled(true)
                    .ignoresSafeArea()
            } else {
                // 영상 자리. 어두운 종이 결의 바탕.
                LinearGradient(
                    colors: [DSColor.cameraScrimLight, DSColor.camera], startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()
            }
            VStack(alignment: .leading, spacing: 0) {
                progressBar
                    .padding(.top, DSSpacing.s2)
                Spacer()
                VStack(alignment: .leading, spacing: DSSpacing.s1 + 2) {
                    Text(.introTitle)
                        .dsTextStyle(.screenTitle)
                        .foregroundStyle(DSColor.onCamera)
                    Text(.introBody)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.onCameraSecondary)
                }
                .padding(.horizontal, DSSpacing.s2)
                .padding(.bottom, DSSpacing.s8 + DSSpacing.s6)
                Button {
                    finish()
                } label: {
                    Text(.introGo).frame(maxWidth: .infinity)
                }
                .dsPrimary(fullWidth: true, tint: DSColor.onCamera)
                .foregroundStyle(DSColor.camera)
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.bottom, DSSpacing.s2)
        }
        // 이 화면 안에서만 어둡게 그린다. `preferredColorScheme`는 앱 창 전체를 바꿔 뒤 화면까지 다크로 섞인다.
        // 전체 화면 안에서 띄울 때는 뿌리(`CoverContent`)가 같은 값을 준다.
        .environment(\.colorScheme, .dark)
        .task { await play() }
    }

    /// 위 진행 막대. 영상(없으면 자리 그림) 길이만큼 찬다.
    private var progressBar: some View {
        TimelineView(.animation) { context in
            let progress = min(1, max(0, context.date.timeIntervalSince(started) / duration))
            GeometryReader { proxy in
                Capsule()
                    .fill(DSColor.onCameraTertiary)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(DSColor.onCamera)
                            .frame(width: proxy.size.width * progress)
                    }
            }
            .frame(height: 3)
        }
        .accessibilityHidden(true)
    }

    private func play() async {
        started = .now
        if let url = Bundle.main.url(forResource: Self.resourceName, withExtension: "mp4") {
            let item = AVPlayerItem(url: url)
            if let length = try? await item.asset.load(.duration).seconds, length.isFinite, length > 0 {
                duration = length
            }
            let player = AVPlayer(playerItem: item)
            player.isMuted = true
            self.player = player
            started = .now
            player.play()
        }
        try? await Task.sleep(for: .seconds(duration))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        player?.pause()
        onFinish()
    }
}
