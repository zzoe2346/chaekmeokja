import Foundation

/// 패키지 안 `openapi.yaml` 사본이 `docs/common/openapi.yaml`과 같은지 본다.
///
/// 빌드 플러그인은 타깃 폴더 안의 파일만 읽어서 사본을 커밋한다(spec "문서 사본").
public enum OpenAPIDocument {
    /// 두 파일의 바이트가 같으면 nil, 다르면 고치는 법을 담은 메시지.
    public static func compare(packageCopy: URL, source: URL) -> String? {
        let copy = try? Data(contentsOf: packageCopy)
        let original = try? Data(contentsOf: source)
        guard let copy, let original else {
            return "openapi.yaml을 읽지 못했다. scripts/sync_openapi.sh로 사본을 다시 만든다."
        }
        if copy == original {
            return nil
        }
        return "Sources/APIClient/openapi.yaml이 docs/common/openapi.yaml과 다르다. scripts/sync_openapi.sh로 사본을 다시 만든다."
    }
}
