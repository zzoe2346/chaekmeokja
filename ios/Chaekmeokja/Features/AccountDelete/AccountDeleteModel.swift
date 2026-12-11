import APIClient
import DesignSystem
import Foundation
import Observation

/// 계정 삭제 사유와 확인(SET-05). 모양은 `v2-DeleteReason`·`v2-DeleteConfirm` 보드.
///
/// 사유 글은 로그에 남기지 않는다. (위험: 데이터노출)
@MainActor
@Observable
final class AccountDeleteModel {
    /// 하나만 고르는 사유 다섯.
    enum Reason: String, CaseIterable, Identifiable {
        case notUsing = "not_using"
        case missingFeature = "missing_feature"
        case privacy
        case hardToUse = "hard_to_use"
        case other

        var id: String { rawValue }

        var title: String {
            switch self {
            case .notUsing: String(localized: .accountDeleteReasonNotUsing)
            case .missingFeature: String(localized: .accountDeleteReasonMissingFeature)
            case .privacy: String(localized: .accountDeleteReasonPrivacy)
            case .hardToUse: String(localized: .accountDeleteReasonHardToUse)
            case .other: String(localized: .accountDeleteReasonOther)
            }
        }
    }

    static var failedBanner: String { String(localized: .accountDeleteFailedBanner) }
    static var confirmBody: String { String(localized: .accountDeleteConfirmBody) }

    /// 게스트는 로그인한 적이 없어 "계정" 대신 "내 데이터"라고 부른다. 설정의 줄 이름과 같다.
    let isGuest: Bool

    /// 화면 제목. 사유 화면을 만들기 전에도 쓰여 게스트인지만 받는다.
    static func title(isGuest: Bool) -> String {
        isGuest ? String(localized: .accountDeleteGuestTitle) : String(localized: .accountDeleteTitle)
    }

    var warningBody: String {
        isGuest ? String(localized: .accountDeleteGuestWarningBody) : String(localized: .accountDeleteWarningBody)
    }

    var afterDeleteBody: String {
        isGuest
            ? String(localized: .accountDeleteGuestAfterDeleteBody) : String(localized: .accountDeleteAfterDeleteBody)
    }

    var reasonFooter: String {
        isGuest ? String(localized: .accountDeleteGuestReasonFooter) : String(localized: .accountDeleteReasonFooter)
    }

    private var failedBanner: String {
        isGuest ? String(localized: .accountDeleteGuestFailedBanner) : Self.failedBanner
    }

    /// 고른 사유. nil이면 고르지 않았다.
    private(set) var reason: Reason?
    /// "기타 사유" 글. 다른 사유로 바꿔도 남기지만 보내지 않는다.
    private(set) var otherText = ""
    /// 확인 화면이 떠 있는지.
    private(set) var isConfirmPresented = false
    /// `DELETE /me`가 도는 중이면 true. 그동안 "지우기"는 꺼지고 화면을 떠날 수 없다.
    private(set) var isDeleting = false
    /// 실패 띠. "계정을 지우지 못했어요. 다시 해 주세요" 또는 422의 서버 문구.
    private(set) var banner: String?
    /// 확인을 열 때 센 안 올라간 사진 수.
    private(set) var pendingPhotos = 0

    private let accountDeleteAPI: any AccountDeleteAPI
    private let pendingPhotoCount: @MainActor () async -> Int
    /// app-config `deletionReasonMaxLength`. nil이면 앱이 막지 않고 서버 422를 보인다.
    private let otherTextMaxLength: Int?
    private let onDeleted: @MainActor () async -> Void

    init(
        accountDeleteAPI: any AccountDeleteAPI,
        pendingPhotoCount: @escaping @MainActor () async -> Int = { 0 },
        otherTextMaxLength: Int? = nil,
        isGuest: Bool = false,
        onDeleted: @escaping @MainActor () async -> Void = {}
    ) {
        self.isGuest = isGuest
        self.accountDeleteAPI = accountDeleteAPI
        self.pendingPhotoCount = pendingPhotoCount
        self.otherTextMaxLength = otherTextMaxLength
        self.onDeleted = onDeleted
    }

    func select(_ reason: Reason) {
        guard !isDeleting else { return }
        // 체크 표시가 옮겨 가고, "기타"면 입력칸이 펼쳐진다.
        DSMotion.perform(DSMotion.press) { self.reason = reason }
    }

    /// 상한을 넘는 글자(Character)는 넣지 않는다.
    func setOtherText(_ text: String) {
        guard !isDeleting else { return }
        if let otherTextMaxLength, text.count > otherTextMaxLength {
            otherText = String(text.prefix(otherTextMaxLength))
        } else {
            otherText = text
        }
    }

    /// "N / 상한". 상한을 모르면 nil.
    var otherTextCounter: String? {
        guard let otherTextMaxLength else { return nil }
        return "\(otherText.count) / \(otherTextMaxLength)"
    }

    /// 확인 본문. 안 올라간 사진이 있으면 그 수를 끝에 더한다.
    var confirmMessage: String {
        guard pendingPhotos > 0 else { return Self.confirmBody }
        return String(localized: .accountDeleteConfirmBodyWithPending(pendingPhotos))
    }

    /// "계속". 안 올라간 사진을 세고 확인을 연다.
    func requestDelete() async {
        guard !isDeleting else { return }
        pendingPhotos = await pendingPhotoCount()
        isConfirmPresented = true
    }

    /// 확인의 "취소".
    func cancelDelete() {
        guard !isDeleting else { return }
        isConfirmPresented = false
    }

    /// 확인의 "지우기". 도는 동안 다시 누르면 무시한다.
    func confirmDelete() async {
        guard !isDeleting else { return }
        isDeleting = true
        DSMotion.perform { banner = nil }
        do {
            try await accountDeleteAPI.deleteAccount(reason: deletionReason)
            await onDeleted()
        } catch APIError.loggedOut {
            // 이미 지운 계정에 다시 보낸 경우 등. 지운 것으로 본다. (위험: 인증)
            await onDeleted()
        } catch {
            fail(ErrorText.serverText(for: error) ?? failedBanner)
        }
    }

    /// 보낼 사유. `other`만 `text`를 앞뒤 공백을 지워 넣고, 비면 뺀다.
    private var deletionReason: DeletionReason? {
        guard let reason else { return nil }
        guard reason == .other else { return DeletionReason(code: reason.rawValue) }
        let trimmed = otherText.trimmingCharacters(in: .whitespacesAndNewlines)
        return DeletionReason(code: reason.rawValue, text: trimmed.isEmpty ? nil : trimmed)
    }

    private func fail(_ message: String) {
        isConfirmPresented = false
        isDeleting = false
        // 실패 줄이 버튼 위에 흐려지며 들어온다.
        DSMotion.perform { banner = message }
    }

    func dismissBanner() {
        DSMotion.perform { banner = nil }
    }
}
