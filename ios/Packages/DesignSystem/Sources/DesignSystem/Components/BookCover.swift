import SwiftUI
import UIKit

/// 책 표지. 기본은 책 제목으로 만든 색 표지이고, 색은 `BookCoverPalette`에서 책마다 늘 같다.
/// `imageURL`(책 검색으로 넣은 책의 표지 그림)이 있으면 그림을 받아 덮는다. 받기 전과 받지 못하면 색 표지 그대로다.
public struct BookCover: View {
    /// 표지 크기. 큰 것(`.l`)은 서재 읽고 있는 책 칸, 중간(`.m`)은 독서 중 위 표지(SEO-232),
    /// 작은 것(`.s`)은 책 줄 앞(책 고르기, 책 거르기, 다 읽은 책, 같은 책 안내).
    public enum Size: Equatable, Sendable {
        /// 글줄 앞의 아주 작은 표지. 22×32pt, 글자 없음. 문장 탭 목록 줄과 한 장씩 장의 출처 줄.
        case xs
        /// 책 줄 앞. 36×52pt, 글자 없음.
        case s
        /// 독서 중 위 표지. 64×92pt, 제목을 표지 안에 쓴다.
        case m
        /// 서재 책장 칸. 제목을 표지 안에 쓴다.
        case l
        /// 홈 히어로의 읽고 있는 책. 112×164pt, 제목을 본명조로 쓴다.
        case xl

        public var width: CGFloat {
            switch self {
            case .xs: 22
            case .s: 36
            case .m: 64
            case .l: 92
            case .xl: 112
            }
        }

        public var height: CGFloat {
            switch self {
            case .xs: 32
            case .s: 52
            case .m: 92
            case .l: 132
            case .xl: 164
            }
        }

        /// 그리는 크기.
        public var frame: CGSize { CGSize(width: width, height: height) }

        /// 표지 안에 제목을 쓰는지. 작은 표지는 너무 작아 줄의 제목이 대신한다.
        public var showsTitle: Bool { self != .s && self != .xs }

        /// 책등 쪽(왼쪽) 모서리.
        var spineRadius: CGFloat {
            switch self {
            case .xs: 2
            case .s, .m: 3
            case .l, .xl: 5
            }
        }

        /// 펼치는 쪽(오른쪽) 모서리.
        var edgeRadius: CGFloat {
            switch self {
            case .xs: 4
            case .s: 6
            case .m: 7
            case .l: 9
            case .xl: 10
            }
        }

        var titleFont: Font {
            switch self {
            case .xs, .s, .m: .caption2.weight(.bold)
            case .l: .subheadline.weight(.bold)
            case .xl: DSFont.serif(.semibold, size: 20, relativeTo: .title3)
            }
        }

        var horizontalPadding: CGFloat {
            switch self {
            case .xs, .s, .m: 7
            case .l: 9
            case .xl: 14
            }
        }

        var verticalPadding: CGFloat {
            switch self {
            case .xs, .s, .m: 8
            case .l: 10
            case .xl: 16
            }
        }

        /// 책등 그늘 너비. 큰 색 표지만 왼쪽에 어두운 띠를 둬 책처럼 보인다.
        var spineShade: CGFloat {
            switch self {
            case .xs, .s, .m: 0
            case .l: 5
            case .xl: 6
            }
        }

        /// 그릴 책등 그늘 너비. 표지 그림(사진)을 덮었으면 띠를 그리지 않는다. 사진에 띠지처럼 보여서다.
        /// 그림을 받기 전이나 받지 못해 색 표지가 보일 때는 `spineShade` 그대로다.
        func spineShade(showsPicture: Bool) -> CGFloat {
            showsPicture ? 0 : spineShade
        }
    }

    let size: Size
    let title: String
    let paletteIndex: Int
    let imageURL: URL?
    @State private var picture: UIImage?

    public init(_ size: Size = .l, title: String, paletteIndex: Int, imageURL: URL? = nil) {
        self.size = size
        self.title = title
        self.paletteIndex = paletteIndex
        self.imageURL = imageURL
        _picture = State(initialValue: imageURL.flatMap(CoverImageStore.cached))
    }

    public var body: some View {
        let spineShade = size.spineShade(showsPicture: picture != nil)
        Group {
            if size.showsTitle, picture == nil {
                Text(title)
                    .font(size.titleFont)
                    .foregroundStyle(.white)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, size.horizontalPadding)
                    .padding(.vertical, size.verticalPadding)
            } else {
                // 작은 표지는 색 면만. 제목은 옆 줄이 읽어 준다.
                Color.clear.accessibilityHidden(true)
            }
        }
        .padding(.leading, spineShade)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(alignment: .leading) {
            ZStack(alignment: .leading) {
                BookCoverPalette.color(at: paletteIndex)
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .accessibilityHidden(true)
                }
                if spineShade > 0 {
                    DSColor.coverSpine.frame(width: spineShade)
                }
            }
            .clipShape(shape)
        }
        .dsAnimation(value: picture != nil)
        .task(id: imageURL) {
            guard let imageURL else {
                picture = nil
                return
            }
            if let loaded = await CoverImageStore.image(for: imageURL) { picture = loaded }
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: size.spineRadius, bottomLeadingRadius: size.spineRadius,
            bottomTrailingRadius: size.edgeRadius, topTrailingRadius: size.edgeRadius)
    }
}

/// 책 표지 그림을 받아 기기에 둔다. 서버는 그림 주소만 갖고, 그림은 앱이 처음 볼 때 한 번 받는다.
/// 디스크 캐시(앱 Caches 폴더, iOS가 공간이 모자라면 지울 수 있다)와 메모리 캐시를 함께 쓴다.
/// 지워져도 서버에 주소가 있으니 다시 받는다. `https`만 받는다.
public enum CoverImageStore {
    /// 디스크 캐시 크기.
    static let diskCapacity = 100 * 1024 * 1024

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("CoverImages", isDirectory: true)
        config.urlCache = URLCache(memoryCapacity: 0, diskCapacity: diskCapacity, directory: directory)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private nonisolated(unsafe) static let memory: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 200
        return cache
    }()

    /// 이미 받아 메모리에 있는 그림. 화면이 처음 그릴 때 색 표지가 번쩍이지 않게 쓴다.
    public static func cached(_ url: URL) -> UIImage? {
        memory.object(forKey: url as NSURL)
    }

    #if DEBUG
        /// 그림을 받지 않고 메모리에 넣는다. 가짜 화면(`-screen`)이 표지 그림을 보이게 쓴다.
        public static func preload(_ image: UIImage, for url: URL) {
            memory.setObject(image, forKey: url as NSURL)
        }
    #endif

    /// 그림을 받는다. 디스크 캐시에 있으면 받지 않는다. 받지 못하면 nil(색 표지가 남는다).
    public static func image(for url: URL) async -> UIImage? {
        if let cached = cached(url) { return cached }
        guard url.scheme == "https" else { return nil }
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
        guard let (data, response) = try? await session.data(for: request),
            (response as? HTTPURLResponse)?.statusCode == 200,
            let image = UIImage(data: data)
        else { return nil }
        memory.setObject(image, forKey: url as NSURL)
        return image
    }
}
