import APIClient
import Foundation
import os

/// 사진 한 장의 업로드 단계.
enum UploadState: String, Codable, Sendable {
    case captured
    case registered
    case put
    case uploaded
}

/// 사진 폴더의 `meta.json`.
struct PhotoMeta: Codable, Equatable, Sendable {
    /// `Idempotency-Key`. 확정 때 만들고 바꾸지 않는다.
    var key: String
    var sessionId: String
    var shotOrder: Int
    var pageNumber: Int?
    var byteSize: Int
    var blurScore: Double
    var replacesPhotoId: String?
    var state: UploadState
    var photoId: String?
    var uploadedAt: Date?
    var createdAt: Date
    /// 등록이 준 PUT 주소와 헤더. `registered`에서 앱을 다시 열어도 PUT을 띄우려고 둔다. 서명이 들어 있어 로그에 남기지 않는다.
    var uploadUrl: URL?
    var uploadHeaders: [String: String]?
}

extension PhotoMeta: CustomStringConvertible {
    /// 서명 주소와 헤더를 담지 않는다.
    var description: String {
        "PhotoMeta(key: \(key), sessionId: \(sessionId), shotOrder: \(shotOrder), state: \(state.rawValue))"
    }
}

/// 백그라운드 PUT. 진짜는 `BackgroundURLSessionUploader`. 끝은 `UploadQueue.uploadFinished(key:succeeded:)`로 알린다.
protocol BackgroundUploader: Sendable {
    /// 그 사진의 PUT을 시스템에 맡긴다. 작업 이름은 사진 키.
    func startUpload(file: URL, to url: URL, headers: [String: String], key: String) async
    /// 그 키의 PUT이 아직 시스템에서 돌고 있나.
    func isUploading(key: String) async -> Bool
    /// 그 키의 PUT을 멈춘다(독서 취소). 돌고 있지 않으면 아무것도 하지 않는다.
    func cancelUpload(key: String) async
}

extension BackgroundUploader {
    /// 멈출 PUT이 없는 구현(가짜, 미리 보기)의 기본.
    func cancelUpload(key: String) async {}
}

/// 모든 사진의 업로드 큐. 폴더 목록이 곧 큐다(`Photos/<userId>/<key>/{photo.jpg, ocr.json, meta.json}`).
actor UploadQueue {
    static let photoFile = "photo.jpg"
    static let metaFile = "meta.json"
    /// 기기 OCR 결과(CAP-07). 확정 때 한 번 만들고, 등록을 다시 보낼 때 같은 바이트를 보낸다. 못 만들면 없다.
    static let ocrFile = "ocr.json"
    /// 사진 폴더가 아닌 것(세션 파일, 단위 6).
    static let sessionsFolder = "sessions"

    private let userDirectory: URL
    private let api: any PhotoUploadAPI
    private let uploader: any BackgroundUploader
    /// 기기 OCR. nil이면 `clientOcr` 없이 등록한다.
    private let ocr: ClientOcrMaker?
    private let now: @Sendable () -> Date
    private var metas: [String: PhotoMeta] = [:]
    /// 지금 단계를 도는 사진 키. 같은 사진은 한 번에 한 단계만(위험: 동시성).
    private var running: Set<String> = []
    /// 도는 동안 온 PUT 끝 알림. 그 단계가 끝나면 넘긴다.
    private var finishedWhileRunning: [String: Bool] = [:]
    /// 지난 트리거 뒤 PUT 실패·`UPLOAD_NOT_FOUND`로 곧바로 다시 올린 사진. 트리거마다 한 번만(무한 되풀이 막기).
    private var retriedSinceTrigger: Set<String> = []
    /// 읽지 못한 `meta.json`(첫 잠금 해제 전, 모르는 형식). 지우지 않고 다음 트리거에 다시 읽는다.
    private var unreadableKeys: Set<String> = []
    /// 사용자가 바뀌어 더 쓰지 않는 큐. 서버를 부르지 않고 폴더를 지우지 않는다.
    private var isStopped = false
    /// `photoLimitReached()` 구독. 등록이 409 `PHOTO_LIMIT_REACHED`를 받으면 그 사진의 sessionId를 보낸다.
    private var limitListeners: [UUID: AsyncStream<String>.Continuation] = [:]

    private static let log = Logger(subsystem: "com.chaekmeokja.app", category: "upload")
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(
        rootDirectory: URL,
        userId: String,
        api: any PhotoUploadAPI,
        uploader: any BackgroundUploader,
        ocr: ClientOcrMaker? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        let photos = rootDirectory.appending(path: "Photos", directoryHint: .isDirectory)
        self.userDirectory = photos.appending(path: userId, directoryHint: .isDirectory)
        self.api = api
        self.uploader = uploader
        self.ocr = ocr
        self.now = now
        Self.prepareDirectory(photos)
        Self.prepareDirectory(userDirectory)
        let loaded = Self.loadQueue(in: userDirectory)
        self.metas = loaded.metas
        self.unreadableKeys = loaded.unreadable
    }

    // MARK: 넣기

    /// 확정 1장. `photo.jpg`, `ocr.json`(만들었으면), `meta.json` 순서로 쓴다. 서버를 부르지 않는다(부르는 쪽이 `trigger()`).
    ///
    /// `clientOcrLimits`(app-config 상한)가 있고 OCR이 있으면 이 JPEG로 기기 OCR을 한다. 실패하거나 상한을 넘으면 `ocr.json` 없이 넣는다.
    @discardableResult
    func enqueue(
        sessionId: String,
        jpeg: Data,
        shotOrder: Int,
        blurScore: Double,
        replacesPhotoId: String? = nil,
        clientOcrLimits: ClientOcrLimits? = nil
    ) async throws -> PhotoMeta {
        guard !isStopped else { throw CocoaError(.fileWriteNoPermission) }
        var clientOcr: Data?
        if let ocr, let clientOcrLimits {
            // 부르는 쪽의 취소와 뗀다. 썸네일 자동 확정은 화면 `.task` 안에서 부르고, 확정이 그 작업을 취소한다.
            // 취소가 Vision까지 가면 OCR 없이 등록된다(2026-11-12 iPhone 확인). 사진 저장처럼 끝까지 한다.
            clientOcr = await Task { await ocr.make(jpeg: jpeg, limits: clientOcrLimits) }.value
        }
        guard !isStopped else { throw CocoaError(.fileWriteNoPermission) }
        let key = UUID().uuidString.lowercased()
        let directory = photoDirectory(key: key)
        Self.prepareDirectory(userDirectory)
        Self.prepareDirectory(directory)
        let meta = PhotoMeta(
            key: key,
            sessionId: sessionId,
            shotOrder: shotOrder,
            pageNumber: nil,
            byteSize: jpeg.count,
            blurScore: blurScore,
            replacesPhotoId: replacesPhotoId,
            state: .captured,
            photoId: nil,
            uploadedAt: nil,
            createdAt: now()
        )
        do {
            try Self.writeReplacing(jpeg, to: directory.appending(path: Self.photoFile))
            if let clientOcr {
                try Self.writeReplacing(clientOcr, to: directory.appending(path: Self.ocrFile))
            }
            try Self.writeReplacing(Self.encoder.encode(meta), to: directory.appending(path: Self.metaFile))
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        metas[key] = meta
        return meta
    }

    // MARK: 돌기

    /// 한 번 돌기. 사진마다 단계를 이어서 가고, 단계 하나는 한 번만 시도한다. 도는 중인 사진은 건너뛴다.
    func trigger() async {
        guard !isStopped else { return }
        retriedSinceTrigger = []
        reloadUnreadable()
        for meta in items() where !running.contains(meta.key) {
            guard !isStopped else { return }
            await advance(key: meta.key)
        }
    }

    /// 사용자가 바뀜. 도는 단계는 끝까지 가도 결과로 폴더를 지우지 않고, 새 단계는 시작하지 않는다.
    func stop() {
        isStopped = true
    }

    /// 백그라운드 PUT의 끝. 성공이면 완료 통보, 실패면 같은 키로 등록부터 다시(이 사진만 한 번).
    func uploadFinished(key: String, succeeded: Bool) async {
        guard !isStopped, metas[key] != nil else { return }
        guard !running.contains(key) else {
            // 그 사진의 단계가 도는 중(PUT을 막 맡긴 참 등). 끝나면 넘긴다.
            finishedWhileRunning[key] = succeeded
            return
        }
        running.insert(key)
        await handleFinished(key: key, succeeded: succeeded)
        await endRun(key: key)
    }

    private func handleFinished(key: String, succeeded: Bool) async {
        guard let meta = metas[key], meta.state == .put else { return }
        if succeeded {
            await notifyUploaded(key: key)
        } else {
            update(key) { $0.state = .captured }
            await retryOnce(key: key)
        }
    }

    /// PUT 실패나 저장소에 파일 없음 뒤 같은 키로 등록부터 다시. 트리거마다 사진 하나에 한 번만.
    private func retryOnce(key: String) async {
        guard !retriedSinceTrigger.contains(key) else { return }
        retriedSinceTrigger.insert(key)
        await registerAndPut(key: key)
    }

    /// 단계를 마침. 도는 동안 온 끝 알림이 있으면 이어서 넘긴다.
    private func endRun(key: String) async {
        while let succeeded = finishedWhileRunning.removeValue(forKey: key) {
            await handleFinished(key: key, succeeded: succeeded)
        }
        running.remove(key)
    }

    private func advance(key: String) async {
        guard metas[key] != nil else { return }
        running.insert(key)
        await step(key: key)
        await endRun(key: key)
    }

    private func step(key: String) async {
        guard let meta = metas[key] else { return }
        switch meta.state {
        case .captured:
            await registerAndPut(key: key)
        case .registered:
            await startPut(key: key)
        case .put:
            // 시스템이 아직 올리는 중이면 끝 알림(`uploadFinished`)을 기다린다.
            guard await !uploader.isUploading(key: key) else { return }
            await notifyUploaded(key: key)
        case .uploaded:
            return
        }
    }

    private func registerAndPut(key: String) async {
        guard await register(key: key) else { return }
        await startPut(key: key)
    }

    /// 등록. `registered`가 되면 true.
    ///
    /// `ocr.json`이 있으면 그 바이트를 그대로 보낸다. 있는데 읽지 못하면(첫 잠금 해제 전) 이번에는 보내지 않고 다음 트리거를 기다린다.
    /// `clientOcr`를 담은 등록이 422면 `ocr.json`을 지우고 `clientOcr` 없이 한 번 더 등록한다(OCR 때문에 사진을 잃지 않게).
    private func register(key: String, sendsClientOcr: Bool = true) async -> Bool {
        guard let meta = metas[key], meta.state == .captured else { return false }
        let ocrURL = photoDirectory(key: key).appending(path: Self.ocrFile)
        var clientOcr: Data?
        if sendsClientOcr, FileManager.default.fileExists(atPath: ocrURL.path) {
            guard let saved = try? Data(contentsOf: ocrURL) else { return false }
            clientOcr = saved
        }
        let request = PhotoRegisterRequest(
            shotOrder: meta.shotOrder,
            byteSize: meta.byteSize,
            blurScore: meta.blurScore,
            pageNumber: meta.pageNumber,
            replacesPhotoId: meta.replacesPhotoId,
            clientOcr: clientOcr
        )
        do {
            let registration = try await api.registerPhoto(
                sessionId: meta.sessionId,
                idempotencyKey: meta.key,
                request: request
            )
            update(key) {
                $0.state = .registered
                $0.photoId = registration.photoId
                $0.uploadUrl = registration.uploadUrl
                $0.uploadHeaders = registration.uploadHeaders
            }
            // 다시 찍기로 바뀐 사진의 캐시는 새 사진이 등록되면 지운다(P-CAP-06).
            if let replaced = meta.replacesPhotoId,
                let old = metas.values.first(where: {
                    $0.photoId == replaced && $0.key != key && $0.state == .uploaded
                })
            {
                deleteFolder(key: old.key)
            }
            return metas[key]?.state == .registered
        } catch APIError.server(status: 422, _, _) where clientOcr != nil {
            // 서버가 기기 OCR 결과를 받지 않았다. 사진은 OCR 없이 올린다(CAP-07).
            Self.log.notice("clientOcr rejected: 422")
            try? FileManager.default.removeItem(at: ocrURL)
            return await register(key: key, sendsClientOcr: false)
        } catch let error as APIError {
            if Self.isDeadEndOnRegister(error) {
                remove(key: key, reason: error)
            }
            return false
        } catch {
            return false
        }
    }

    private func startPut(key: String) async {
        guard !isStopped, let meta = metas[key], meta.state == .registered, let url = meta.uploadUrl else { return }
        let alreadyUploading = await uploader.isUploading(key: key)
        // 맡기기 전에 `put`으로 적는다. 맡긴 PUT이 곧바로 끝나도 끝 알림이 `put` 사진을 찾는다.
        update(key) { $0.state = .put }
        guard metas[key]?.state == .put, !alreadyUploading else { return }
        await uploader.startUpload(
            file: photoDirectory(key: key).appending(path: Self.photoFile),
            to: url,
            headers: meta.uploadHeaders ?? [:],
            key: key
        )
    }

    private func notifyUploaded(key: String) async {
        guard let meta = metas[key], meta.state == .put, let photoId = meta.photoId else { return }
        do {
            try await api.markUploaded(photoId: photoId)
            update(key) {
                $0.state = .uploaded
                $0.uploadedAt = now()
                $0.uploadUrl = nil
                $0.uploadHeaders = nil
            }
        } catch APIError.server(status: 409, code: "UPLOAD_NOT_FOUND", _) {
            // 저장소에 파일이 없다. 같은 키로 등록부터 다시.
            update(key) { $0.state = .captured }
            await retryOnce(key: key)
        } catch let error as APIError {
            if Self.isDeadEndOnUploaded(error) {
                remove(key: key, reason: error)
            }
        } catch {
            return
        }
    }

    /// 갈 곳이 없는 사진. 남겨 두면 영원히 다시 시도한다.
    private static func isDeadEndOnRegister(_ error: APIError) -> Bool {
        guard case .server(let status, let code, _) = error else { return false }
        switch (status, code) {
        case (409, "SESSION_CLOSED"), (409, "PHOTO_LIMIT_REACHED"), (409, "INVALID_STATE"), (404, _), (413, _),
            (422, _):
            return true
        default:
            return false
        }
    }

    private static func isDeadEndOnUploaded(_ error: APIError) -> Bool {
        guard case .server(let status, let code, _) = error else { return false }
        return (status == 409 && code == "INVALID_STATE") || status == 404
    }

    // MARK: 보기

    /// 찍은 순서대로.
    func items() -> [PhotoMeta] {
        metas.values.sorted { ($0.createdAt, $0.shotOrder, $0.key) < ($1.createdAt, $1.shotOrder, $1.key) }
    }

    /// `uploaded`가 아닌 수.
    func pendingCount() -> Int {
        metas.values.count { $0.state != .uploaded }
    }

    func pendingCount(sessionId: String) -> Int {
        metas.values.count { $0.sessionId == sessionId && $0.state != .uploaded }
    }

    /// 아직 등록하지 않은(`captured`) 수. 서버 `photoCount`에 없는 사진.
    func unregisteredCount(sessionId: String) -> Int {
        metas.values.count { $0.sessionId == sessionId && $0.state == .captured }
    }

    /// 그 사진의 기기 파일. 없으면 nil.
    func localImage(photoId: String) -> URL? {
        guard let meta = metas.values.first(where: { $0.photoId == photoId }) else { return nil }
        let file = photoDirectory(key: meta.key).appending(path: Self.photoFile)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    func photoDirectory(key: String) -> URL {
        userDirectory.appending(path: key, directoryHint: .isDirectory)
    }

    /// 이 사용자 폴더 전체(사용자가 한 로그아웃, 계정 삭제). 폴더를 다시 만들지 않는다.
    /// 지운 뒤 이 큐는 멈춘다(로그아웃 중에 넣은 사진이 폴더를 되살리지 않게).
    func removeAll() {
        isStopped = true
        try? FileManager.default.removeItem(at: userDirectory)
        metas = [:]
        unreadableKeys = []
    }

    /// 독서 취소(SEO-181). 그 세션 사진을 단계와 관계없이 모두 지우고, 시스템에서 올리는 중인 PUT은 멈춘다.
    /// 아직 등록하지 않은 사진은 서버가 모르므로 여기서만 지워진다. 세션 파일도 지운다. 다른 세션 사진은 그대로.
    func removeSession(sessionId: String) async {
        let keys = metas.values.filter { $0.sessionId == sessionId }.map(\.key)
        // 먼저 메모리에서 빼서, 도는 단계(등록 응답 대기 등)가 끝나도 폴더를 되살리거나 PUT을 맡기지 않게 한다.
        for key in keys {
            metas[key] = nil
            finishedWhileRunning[key] = nil
        }
        // 파일을 읽는 PUT을 먼저 멈추고 폴더를 지운다.
        for key in keys {
            await uploader.cancelUpload(key: key)
        }
        for key in keys {
            try? FileManager.default.removeItem(at: photoDirectory(key: key))
        }
        try? FileManager.default.removeItem(at: sessionFileURL(sessionId: sessionId))
    }

    // MARK: 지우기 (P-CAP-06)

    /// 앞으로 올 때. 오래된 `uploaded` 캐시(정확히 그 날수는 남김), 그다음 크기 합을 넘는 만큼 오래된 것부터 지운다.
    /// `uploaded`가 아닌 것은 지우지 않는다.
    func pruneCache(maxAgeDays: Int, maxMegabytes: Int) {
        let current = now()
        let maxAge = TimeInterval(maxAgeDays) * 24 * 60 * 60
        var uploaded = metas.values
            .filter { $0.state == .uploaded }
            .sorted { ($0.uploadedAt ?? .distantPast, $0.key) < ($1.uploadedAt ?? .distantPast, $1.key) }
        for meta in uploaded where current.timeIntervalSince(meta.uploadedAt ?? .distantPast) > maxAge {
            deleteFolder(key: meta.key)
        }
        uploaded.removeAll { metas[$0.key] == nil }
        let limit = Int64(maxMegabytes) * 1024 * 1024
        var total = uploaded.reduce(Int64(0)) { $0 + fileSize(key: $1.key) }
        for meta in uploaded where total > limit {
            total -= fileSize(key: meta.key)
            deleteFolder(key: meta.key)
        }
    }

    /// `AuthEvent.loggedOut`. `uploaded` 캐시만 지운다. 안 올라간 사진은 같은 사용자가 다시 로그인하면 이어 올린다.
    func removeUploaded() {
        for meta in metas.values where meta.state == .uploaded {
            deleteFolder(key: meta.key)
        }
    }

    private func fileSize(key: String) -> Int64 {
        let file = photoDirectory(key: key).appending(path: Self.photoFile)
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value
        return size ?? 0
    }

    private func deleteFolder(key: String) {
        try? FileManager.default.removeItem(at: photoDirectory(key: key))
        metas[key] = nil
    }

    // MARK: 알림

    /// 한도로 지운 사진의 sessionId(409 `PHOTO_LIMIT_REACHED`). 부를 때마다 새 스트림.
    func photoLimitReached() -> AsyncStream<String> {
        let (stream, continuation) = AsyncStream<String>.makeStream()
        let id = UUID()
        limitListeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stopListening(id) }
        }
        return stream
    }

    private func stopListening(_ id: UUID) {
        limitListeners[id] = nil
    }

    // MARK: 디스크

    private func update(_ key: String, _ change: (inout PhotoMeta) -> Void) {
        guard var meta = metas[key] else { return }
        change(&meta)
        do {
            try Self.writeReplacing(
                Self.encoder.encode(meta), to: photoDirectory(key: key).appending(path: Self.metaFile))
            metas[key] = meta
        } catch {
            // 디스크에 못 쓰면 메모리도 바꾸지 않는다. 다음 돌기에 같은 단계를 다시 한다.
            Self.log.error("meta write failed")
        }
    }

    private func remove(key: String, reason: APIError) {
        // 바뀐 사용자의 토큰으로 받은 404일 수 있다. 앞 사용자 사진은 지우지 않는다.
        guard !isStopped else { return }
        if case .server(let status, let code, _) = reason {
            Self.log.notice("photo dropped: \(status, privacy: .public) \(code, privacy: .public)")
            if code == "PHOTO_LIMIT_REACHED", let sessionId = metas[key]?.sessionId {
                for listener in limitListeners.values { listener.yield(sessionId) }
            }
        }
        try? FileManager.default.removeItem(at: photoDirectory(key: key))
        metas[key] = nil
    }

    private func reloadUnreadable() {
        for key in unreadableKeys {
            let directory = photoDirectory(key: key)
            if let meta = Self.readMeta(in: directory) {
                metas[key] = meta
                unreadableKeys.remove(key)
            } else if !FileManager.default.fileExists(atPath: directory.path) {
                unreadableKeys.remove(key)
            }
        }
    }

    private static func readMeta(in directory: URL) -> PhotoMeta? {
        guard let data = try? Data(contentsOf: directory.appending(path: metaFile)),
            let meta = try? decoder.decode(PhotoMeta.self, from: data),
            meta.key == directory.lastPathComponent
        else { return nil }
        return meta
    }

    /// 폴더를 읽어 큐를 채운다. `meta.json`이나 `photo.jpg`가 없는 폴더(쓰다 만 것)는 지운다.
    /// `meta.json`이 있는데 읽지 못하면(첫 잠금 해제 전, 모르는 형식) 지우지 않고 `unreadable`에 둔다.
    private static func loadQueue(in directory: URL) -> (metas: [String: PhotoMeta], unreadable: Set<String>) {
        let manager = FileManager.default
        guard
            let entries = try? manager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey]
            )
        else { return ([:], []) }
        var metas: [String: PhotoMeta] = [:]
        var unreadable: Set<String> = []
        for entry in entries where entry.lastPathComponent != sessionsFolder {
            let isDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDirectory else {
                try? manager.removeItem(at: entry)
                continue
            }
            guard manager.fileExists(atPath: entry.appending(path: photoFile).path),
                manager.fileExists(atPath: entry.appending(path: metaFile).path)
            else {
                try? manager.removeItem(at: entry)
                continue
            }
            guard let meta = readMeta(in: entry) else {
                unreadable.insert(entry.lastPathComponent)
                continue
            }
            // 사진·OCR·meta 말고 남은 것은 쓰다 만 임시 파일이다.
            let kept: Set<String> = [photoFile, ocrFile, metaFile]
            let leftovers = (try? manager.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil)) ?? []
            for file in leftovers where !kept.contains(file.lastPathComponent) {
                try? manager.removeItem(at: file)
            }
            metas[meta.key] = meta
        }
        return (metas, unreadable)
    }

    /// 파일 보호와 백업 제외를 켠 폴더(위험: 데이터노출).
    private static func prepareDirectory(_ directory: URL) {
        let manager = FileManager.default
        try? manager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        try? manager.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: directory.path
        )
        excludeFromBackup(directory)
    }

    /// 임시 파일에 쓴 뒤 이름 바꾸기. 도중에 앱이 죽어도 반쪽 파일이 제 이름으로 남지 않는다.
    private static func writeReplacing(_ data: Data, to file: URL) throws {
        let temporary = file.deletingLastPathComponent().appending(
            path: ".\(file.lastPathComponent).\(UUID().uuidString).tmp")
        try data.write(to: temporary, options: [.completeFileProtectionUntilFirstUserAuthentication])
        guard rename(temporary.path, file.path) == 0 else {
            try? FileManager.default.removeItem(at: temporary)
            throw CocoaError(.fileWriteUnknown)
        }
        excludeFromBackup(file)
    }

    private static func excludeFromBackup(_ item: URL) {
        var item = item
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? item.setResourceValues(values)
    }

    // MARK: 세션 파일 (`sessions/<sessionId>.json`)

    /// S05에 들어올 때. max(파일 값, 서버 `photoCount` + 1)로 맞춰 쓰고 돌려준다.
    /// 큐에 든 이 세션 사진 다음 자리도 넘지 않게 한다(파일을 잃어도 자리가 겹치지 않게).
    func alignShotOrder(sessionId: String, serverPhotoCount: Int) -> Int {
        let read = readSessionFile(sessionId: sessionId)
        var file = read.file ?? SessionFile()
        file.nextShotOrder = max(file.nextShotOrder ?? 0, serverPhotoCount + 1, queuedNextShotOrder(sessionId))
        if read.canWrite { writeSessionFile(file, sessionId: sessionId) }
        return file.nextShotOrder ?? serverPhotoCount + 1
    }

    /// 다음 사진의 `shotOrder`를 꺼내고 하나 올린다. 파일이 없으면 1부터(큐에 든 사진 다음 자리보다 작지 않게).
    func takeShotOrder(sessionId: String) -> Int {
        let read = readSessionFile(sessionId: sessionId)
        var file = read.file ?? SessionFile()
        let order = max(file.nextShotOrder ?? 1, queuedNextShotOrder(sessionId))
        file.nextShotOrder = order + 1
        if read.canWrite { writeSessionFile(file, sessionId: sessionId) }
        return order
    }

    /// 처음 누른 "독서 끝" 시각. 없으면 `proposed`를 적고 돌려준다. 앱이 죽었다 다시 열어도 같은 값(SES-03).
    func firstEndedAt(sessionId: String, proposed: Date) -> Date {
        let read = readSessionFile(sessionId: sessionId)
        if let endedAt = read.file?.endedAt { return endedAt }
        guard read.canWrite else { return proposed }
        var file = read.file ?? SessionFile()
        file.endedAt = proposed
        writeSessionFile(file, sessionId: sessionId)
        return proposed
    }

    /// 마치기 키. 있으면 그것, 없으면 새로 만들어 적는다.
    func completeKey(sessionId: String) -> String {
        let read = readSessionFile(sessionId: sessionId)
        if let key = read.file?.completeKey { return key }
        let key = UUID().uuidString.lowercased()
        guard read.canWrite else { return key }
        var file = read.file ?? SessionFile()
        file.completeKey = key
        writeSessionFile(file, sessionId: sessionId)
        return key
    }

    /// 마치기 200 뒤.
    func clearCompleteKey(sessionId: String) {
        let read = readSessionFile(sessionId: sessionId)
        guard read.canWrite, var file = read.file, file.completeKey != nil else { return }
        file.completeKey = nil
        writeSessionFile(file, sessionId: sessionId)
    }

    func storedCompleteKey(sessionId: String) -> String? {
        readSessionFile(sessionId: sessionId).file?.completeKey
    }

    /// 찍은 직후 고른 문장(사진 한 장). 같은 사진은 덮어쓴다. 되짚어 보기가 이 값으로 미리 고른다.
    /// 세션 파일에 두어 앱을 껐다 켜도 남고, 독서 취소(`removeSession`)에 함께 지워진다.
    func saveCapturePick(sessionId: String, photoId: String, ranges: [ReviewRange]) {
        let read = readSessionFile(sessionId: sessionId)
        guard read.canWrite else { return }
        var file = read.file ?? SessionFile()
        var picks = file.capturePicks ?? [:]
        picks[photoId] = ranges.sorted { $0.start < $1.start }
        file.capturePicks = picks
        writeSessionFile(file, sessionId: sessionId)
    }

    /// 그 세션에서 찍을 때 고른 문장(photoId → 범위).
    func capturePicks(sessionId: String) -> [String: [ReviewRange]] {
        readSessionFile(sessionId: sessionId).file?.capturePicks ?? [:]
    }

    /// 다 올라간(`uploaded`) 그 키 사진의 `photoId`. 아직이면 nil.
    func uploadedPhotoId(key: String) -> String? {
        guard let meta = metas[key], meta.state == .uploaded else { return nil }
        return meta.photoId
    }

    private func queuedNextShotOrder(_ sessionId: String) -> Int {
        (metas.values.filter { $0.sessionId == sessionId }.map(\.shotOrder).max() ?? 0) + 1
    }

    nonisolated func sessionFileURL(sessionId: String) -> URL {
        userDirectory.appending(path: Self.sessionsFolder, directoryHint: .isDirectory)
            .appending(path: "\(sessionId).json")
    }

    /// 깨진 JSON(쓰다 만 파일)은 없는 것으로 보고 지운다.
    /// 첫 잠금 해제 전처럼 읽지 못한 것은 지우지도 덮어쓰지도 않는다(`canWrite` false).
    private func readSessionFile(sessionId: String) -> (file: SessionFile?, canWrite: Bool) {
        let url = sessionFileURL(sessionId: sessionId)
        guard FileManager.default.fileExists(atPath: url.path) else { return (nil, true) }
        guard let data = try? Data(contentsOf: url) else { return (nil, false) }
        guard let file = try? Self.decoder.decode(SessionFile.self, from: data) else {
            try? FileManager.default.removeItem(at: url)
            return (nil, true)
        }
        return (file, true)
    }

    private func writeSessionFile(_ file: SessionFile, sessionId: String) {
        guard !isStopped else { return }
        let url = sessionFileURL(sessionId: sessionId)
        Self.prepareDirectory(userDirectory)
        Self.prepareDirectory(url.deletingLastPathComponent())
        guard let data = try? Self.encoder.encode(file) else { return }
        try? Self.writeReplacing(data, to: url)
    }
}

/// 세션 파일. 마치기 키(단위 11)도 여기 둔다.
struct SessionFile: Codable, Equatable, Sendable {
    var nextShotOrder: Int?
    /// 처음 누른 "독서 끝" 시각.
    var endedAt: Date?
    /// 마치기 `Idempotency-Key`. 200을 받을 때까지 같은 키(REV-12).
    var completeKey: String?
    /// 찍은 직후 고른 문장(photoId → 범위). 저장과 확정은 되짚어 보기 끝에서 한다.
    var capturePicks: [String: [ReviewRange]]?
}

extension UploadQueue: CapturePickStore {}
