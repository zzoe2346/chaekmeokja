import AVKit
import DesignSystem
import SwiftUI

/// 찍는 영상(온보딩 Video 보드). 여러 책을 찍는 장면을 이어 붙인 세로 영상.
///
/// 영상 파일은 앱 번들의 `OnboardingIntro.mp4`(`Resources/OnboardingIntro.mp4`). 영상은 끝없이 되풀이하고
/// "문장 고르러 가기"를 눌러야 넘어간다(끝 장면이 첫 장면으로 이어지게 만든 영상).
/// 없으면 어두운 자리 그림과 진행 막대만 보이고 `placeholderSeconds` 뒤 넘어간다.
///
/// 화면이 올라오는 동안 깜빡이지 않게, 영상 첫 장면 그림(`OnboardingIntroPoster.jpg`)을 먼저 깔고
/// 영상은 첫 장면을 그릴 준비가 된 뒤에 그 위에 보인다.
struct IntroVideoView: View {
    /// 영상 파일 이름(확장자 없이). 이 이름으로 `Resources/`에 넣으면 동기화 폴더라 번들에 들어간다.
    static let resourceName = "OnboardingIntro"
    /// 영상 파일이 없을 때 넘어가기까지.
    static let placeholderSeconds: Double = 6

    /// 영상 첫 장면 그림 이름(확장자 jpg).
    static let posterName = "OnboardingIntroPoster"

    let onFinish: () -> Void

    /// 화면을 처음 그릴 때부터 있다. 그래서 자리 그림·진행 막대가 잠깐 보였다 사라지지 않는다.
    @State private var player: AVQueuePlayer?
    /// 영상을 되풀이하는 것. 붙잡고 있어야 되풀이가 이어진다.
    @State private var looper: AVPlayerLooper?
    @State private var poster: UIImage?
    @State private var started = Date.now
    @State private var finished = false

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        if let url = Bundle.main.url(forResource: Self.resourceName, withExtension: "mp4") {
            let player = AVQueuePlayer()
            player.isMuted = true
            _looper = State(initialValue: AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url)))
            _player = State(initialValue: player)
            let posterURL = Bundle.main.url(forResource: Self.posterName, withExtension: "jpg")
            _poster = State(initialValue: posterURL.flatMap { UIImage(contentsOfFile: $0.path) })
        }
    }

    var body: some View {
        ZStack {
            DSColor.camera.ignoresSafeArea()
            if let player {
                if let poster {
                    // 영상과 같이 화면을 꽉 채운다. 넘친 양옆은 잘라 레이아웃을 밀지 않게 한다.
                    Color.clear
                        .overlay {
                            Image(uiImage: poster)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipped()
                        .ignoresSafeArea()
                }
                IntroPlayerView(player: player)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            } else {
                // 영상 자리. 어두운 종이 결의 바탕.
                LinearGradient(
                    colors: [DSColor.cameraScrimLight, DSColor.camera], startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()
            }
            VStack(alignment: .leading, spacing: 0) {
                // 막대는 다 차면 넘어간다는 뜻이다. 되풀이하는 영상에는 두지 않는다.
                if player == nil {
                    progressBar
                        .padding(.top, DSSpacing.s2)
                }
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
        .environment(\.colorScheme, .dark)
        .task { await play() }
    }

    /// 위 진행 막대. 영상이 없을 때 자리 그림 시간만큼 찬다.
    private var progressBar: some View {
        TimelineView(.animation) { context in
            let progress = min(1, max(0, context.date.timeIntervalSince(started) / Self.placeholderSeconds))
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
        if let player {
            player.play()
            return
        }
        try? await Task.sleep(for: .seconds(Self.placeholderSeconds))
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        player?.pause()
        onFinish()
    }
}

/// 되풀이 영상을 그리는 판. 첫 장면을 그릴 준비가 되기 전에는 비워 두어 아래 첫 장면 그림이 보인다.
/// 시스템 `VideoPlayer`는 준비 전 검은 판을 그려 화면이 올라올 때 깜빡인다.
private struct IntroPlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        // 화면을 꽉 채운다. 영상은 양옆이 약 9% 잘려도 내용이 안에 들어오게 만들었다.
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {}

    final class PlayerLayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        private var readyObservation: NSKeyValueObservation?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            playerLayer.opacity = 0
            readyObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) {
                [weak self] layer, _ in
                let ready = layer.isReadyForDisplay
                Task { @MainActor in self?.playerLayer.opacity = ready ? 1 : 0 }
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    }
}
