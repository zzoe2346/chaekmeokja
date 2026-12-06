import APIClient
import Foundation

/// 사진 큐를 쓰지 않는 곳(테스트, 미리 보기)의 빈 구현.
struct NoPhotoUploadAPI: PhotoUploadAPI {
    func registerPhoto(sessionId: String, idempotencyKey: String, request: PhotoRegisterRequest) async throws
        -> PhotoRegistration
    {
        throw APIError.unexpected(status: 0)
    }

    func markUploaded(photoId: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

struct NoBackgroundUploader: BackgroundUploader {
    func startUpload(file: URL, to url: URL, headers: [String: String], key: String) async {}
    func isUploading(key: String) async -> Bool { false }
    func cancelUpload(key: String) async {}
}

struct NoSessionReadingAPI: SessionReadingAPI {
    func session(id: String) async throws -> ReadingSession {
        throw APIError.unexpected(status: 0)
    }

    func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        throw APIError.unexpected(status: 0)
    }
}

struct NoSessionCancelAPI: SessionCancelAPI {
    func cancelSession(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

/// 되짚어 보기 API가 없는 자리(미리 보기, 다른 화면만 보는 테스트).
struct NoReviewAPI: ReviewAPI {
    func review(sessionId: String, ifNoneMatch: String?) async throws -> ReviewFetch {
        throw APIError.unexpected(status: 0)
    }
}

/// 다른 문장 API가 없는 자리.
struct NoReviewSentencesAPI: ReviewSentencesAPI {
    func sentences(photoId: String) async throws -> [ReviewSentence] {
        throw APIError.unexpected(status: 0)
    }
}

/// AI 추천 받기 API가 없는 자리.
struct NoReviewRecommendAPI: ReviewRecommendAPI {
    func requestRecommendation(sessionId: String, photoId: String) async throws -> ReviewRecommendation {
        throw APIError.unexpected(status: 0)
    }
}

/// 되짚어 보기 저장 API가 없는 자리.
struct NoReviewSaveAPI: ReviewSaveAPI {
    func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {
        throw APIError.unexpected(status: 0)
    }

    func completeReview(sessionId: String, idempotencyKey: String) async throws -> ReviewNext {
        throw APIError.unexpected(status: 0)
    }
}

struct NoActionSuggestionAPI: ActionSuggestionAPI {
    func suggestions(sessionId: String) async throws -> ActionSuggestions {
        throw APIError.unexpected(status: 0)
    }

    func regenerate(sessionId: String, keepIds: [String]) async throws -> ActionSuggestions {
        throw APIError.unexpected(status: 0)
    }

    func finish(sessionId: String, accept: [ActionAccept], idempotencyKey: String) async throws
        -> [SessionSummaryAction]
    {
        throw APIError.unexpected(status: 0)
    }
}

struct NoMeAPI: MeAPI {
    func me() async throws -> Me {
        throw APIError.unexpected(status: 0)
    }
}

struct NoSessionSummaryAPI: SessionSummaryAPI {
    func summary(sessionId: String) async throws -> SessionSummary {
        throw APIError.unexpected(status: 0)
    }
}

struct NoStatsAPI: StatsAPI {
    func monthlyStats(month: String?) async throws -> MonthlyStats {
        throw APIError.unexpected(status: 0)
    }
}
