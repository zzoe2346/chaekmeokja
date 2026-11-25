import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
struct UploadQueueTests {
    @Test(
        "CAP-04 V29 확정 1장 → 등록 본문 shotOrder·byteSize·blurScore·contentType image/jpeg, 헤더 키 = meta key. 201 → PUT 1건(받은 주소, 헤더, 그 파일). 전송 끝 → uploaded 1번, 202 → uploaded"
    )
    func registersPutsAndMarksUploaded() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let registration = UploadQueueFixtures.registration(photoId: "ph_v29", number: 1)
        harness.api.scriptRegister(.success(registration))

        let meta = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 1)
        let call = try #require(harness.api.registerCalls.first)
        #expect(call.sessionId == "se_1")
        #expect(call.idempotencyKey == meta.key)
        #expect(call.request.shotOrder == 1)
        #expect(call.request.byteSize == 2_002)
        #expect(call.request.blurScore == 0.8)
        #expect(call.request.contentType == "image/jpeg")
        #expect(call.request.pageNumber == nil)
        #expect(call.request.replacesPhotoId == nil)

        #expect(harness.uploader.starts.count == 1)
        let start = try #require(harness.uploader.starts.first)
        #expect(start.url == registration.uploadUrl)
        #expect(start.headers == registration.uploadHeaders)
        #expect(start.key == meta.key)
        let photoFile = await harness.queue.photoDirectory(key: meta.key).appendingPathComponent("photo.jpg")
        #expect(start.file.resolvingSymlinksInPath().path == photoFile.resolvingSymlinksInPath().path)
        #expect(try Data(contentsOf: start.file) == UploadQueueFixtures.jpeg)
        // PUT이 아직 시스템에서 도는 동안에는 완료 통보를 부르지 않는다
        #expect(harness.api.uploadedCalls.isEmpty)
        #expect(await harness.item(meta.key)?.state == .put)

        await harness.finishUpload(key: meta.key, succeeded: true)

        #expect(harness.api.uploadedCalls == ["ph_v29"])
        let uploaded = try #require(await harness.item(meta.key))
        #expect(uploaded.state == .uploaded)
        #expect(uploaded.photoId == "ph_v29")
        #expect(harness.api.registerCalls.count == 1)
        #expect(harness.uploader.starts.count == 1)
    }

    @Test(
        "CAP-05 V30 등록이 연결 실패 → captured에 머묾. 연결 복구 알림 → 같은 Idempotency-Key로 등록 1번 더. 대조군: 다른 사진 → 다른 키"
    )
    func retriesWithSameKeyAfterOffline() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        harness.api.scriptRegister(.failure(UploadQueueFixtures.offline))

        let first = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 1)
        #expect(await harness.item(first.key)?.state == .captured)
        #expect(harness.uploader.starts.isEmpty)

        // 연결 복구 알림
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 2)
        #expect(harness.api.registerCalls.map(\.idempotencyKey) == [first.key, first.key])
        #expect(await harness.item(first.key)?.state == .put)

        // 대조군: 다른 사진
        let second = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.7)
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 3)
        let secondKey = try #require(harness.api.registerCalls.last?.idempotencyKey)
        #expect(secondKey == second.key)
        #expect(secondKey != first.key)
    }

    @Test("CAP-05 V31 PUT 실패(403) → 같은 키로 등록 1번 더, 새 주소로 PUT 1건 더")
    func putFailureReregistersWithSameKey() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let firstRegistration = UploadQueueFixtures.registration(photoId: "ph_v31", number: 1)
        let secondRegistration = UploadQueueFixtures.registration(photoId: "ph_v31", number: 2)
        harness.api.scriptRegister(.success(firstRegistration), .success(secondRegistration))

        let meta = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 1)
        #expect(harness.uploader.starts.map(\.url) == [firstRegistration.uploadUrl])

        // 저장소가 403(주소 만료)으로 PUT을 거절
        await harness.finishUpload(key: meta.key, succeeded: false)

        #expect(harness.api.registerCalls.count == 2)
        #expect(harness.api.registerCalls.map(\.idempotencyKey) == [meta.key, meta.key])
        #expect(harness.uploader.starts.count == 2)
        #expect(harness.uploader.starts.last?.url == secondRegistration.uploadUrl)
        #expect(harness.uploader.starts.last?.headers == secondRegistration.uploadHeaders)
        #expect(harness.uploader.starts.last?.key == meta.key)
        #expect(harness.api.uploadedCalls.isEmpty)
    }

    @Test("CAP-05 V31 완료 통보 409 UPLOAD_NOT_FOUND → 같은 키로 등록부터 다시")
    func uploadNotFoundReregisters() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        harness.api.scriptUploaded(.failure(UploadQueueFixtures.uploadNotFound))

        let meta = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await harness.queue.trigger()
        #expect(harness.api.registerCalls.count == 1)

        await harness.finishUpload(key: meta.key, succeeded: true)

        #expect(harness.api.uploadedCalls.count == 1)
        #expect(harness.api.registerCalls.count == 2)
        #expect(harness.api.registerCalls.map(\.idempotencyKey) == [meta.key, meta.key])
        #expect(await harness.item(meta.key)?.state != .uploaded)
    }

    @Test(
        "CAP-05 V32 큐 3장(captured, registered, put)을 남기고 UploadQueue를 새로 만듦 → 셋 다 이어서 각자 다음 단계 1번씩"
    )
    func reopenedQueueContinuesEachPhoto() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let before = UploadQueueHarness(directory: directory)
        let captured = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        let registered = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8)
        let put = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 3, blurScore: 0.8)
        before.api.failRegister(key: captured.key, with: UploadQueueFixtures.offline)
        await before.queue.trigger()
        // 등록은 됐지만 PUT을 띄우기 전에 앱이 꺼진 사진
        let registeredDirectory = await before.queue.photoDirectory(key: registered.key)
        try UploadQueueFixtures.rewriteState(in: registeredDirectory, to: "registered")
        let registeredBefore = try #require(before.uploader.starts.first { $0.key == registered.key })
        let putPhotoId = try #require(await before.item(put.key)?.photoId)

        // 앱 다시 열기: 시스템에는 도는 PUT이 없다
        let after = before.reopened()
        #expect(await after.item(captured.key)?.state == .captured)
        #expect(await after.item(registered.key)?.state == .registered)
        #expect(await after.item(put.key)?.state == .put)

        await after.queue.trigger()

        // captured → 등록 1번, PUT 1건
        #expect(after.api.registerCalls.map(\.idempotencyKey) == [captured.key])
        #expect(after.uploader.starts.filter { $0.key == captured.key }.count == 1)
        // registered → PUT 1건(둔 주소), 등록 없음
        let registeredStarts = after.uploader.starts.filter { $0.key == registered.key }
        #expect(registeredStarts.count == 1)
        #expect(registeredStarts.first?.url == registeredBefore.url)
        #expect(registeredStarts.first?.headers == registeredBefore.headers)
        // put → 완료 통보 1번, PUT 없음
        #expect(after.api.uploadedCalls == [putPhotoId])
        #expect(after.uploader.starts.filter { $0.key == put.key }.isEmpty)
        #expect(await after.item(put.key)?.state == .uploaded)
    }

    @Test("CAP-05 V33 앞으로 옴과 연결 복구 알림이 동시에 → 같은 사진의 등록 1번, PUT 1건. 대조군: 두 장이면 등록 2번")
    func overlappingTriggersRegisterOnce() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let gate = UploadGate()
        harness.api.holdRegister(gate)
        let meta = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)

        async let foreground: Void = harness.queue.trigger()
        #expect(await UploadQueueWaiting.until { harness.api.registerCalls.count == 1 })
        async let reconnect: Void = harness.queue.trigger()
        // 둘째 돌기가 같은 사진을 또 등록하는지 넉넉히 기다린다
        _ = await UploadQueueWaiting.until(timeout: .milliseconds(300)) { harness.api.registerCalls.count > 1 }
        gate.open()
        _ = await (foreground, reconnect)

        #expect(harness.api.registerCalls.map(\.idempotencyKey) == [meta.key])
        #expect(harness.uploader.starts.count == 1)

        // 대조군: 두 장
        let controlDirectory = UploadQueueDirectory()
        defer { controlDirectory.tearDown() }
        let control = UploadQueueHarness(directory: controlDirectory)
        let controlGate = UploadGate()
        control.api.holdRegister(controlGate)
        let one = try await control.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        let two = try await control.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8)

        async let controlForeground: Void = control.queue.trigger()
        #expect(await UploadQueueWaiting.until { control.api.registerCalls.count >= 1 })
        async let controlReconnect: Void = control.queue.trigger()
        _ = await UploadQueueWaiting.until(timeout: .milliseconds(300)) { control.api.registerCalls.count > 1 }
        controlGate.open()
        _ = await (controlForeground, controlReconnect)

        #expect(control.api.registerCalls.count == 2)
        #expect(Set(control.api.registerCalls.map(\.idempotencyKey)) == [one.key, two.key])
        #expect(control.uploader.starts.count == 2)
    }

    @Test(
        "CAP-04 V36 meta.json 없이 photo.jpg만 있는 폴더, photo.jpg 없이 쓰다 만 임시 파일 → 큐를 만들 때 둘 다 지워짐, 큐 0장. 대조군: 둘 다 있는 폴더 → 큐 1장"
    )
    func startupRemovesHalfWrittenFolders() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let fileManager = FileManager.default
        let userDirectory = directory.userDirectory()
        let photoOnly = userDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: photoOnly, withIntermediateDirectories: true)
        try UploadQueueFixtures.jpeg.write(to: photoOnly.appendingPathComponent("photo.jpg"))
        let tempOnly = userDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: tempOnly, withIntermediateDirectories: true)
        try Data(UploadQueueFixtures.jpeg.prefix(100))
            .write(to: tempOnly.appendingPathComponent("photo.jpg.tmp-\(UUID().uuidString)"))

        let harness = UploadQueueHarness(directory: directory)

        #expect(await harness.queue.items().isEmpty)
        #expect(await harness.queue.pendingCount() == 0)
        #expect(!fileManager.fileExists(atPath: photoOnly.path))
        #expect(!fileManager.fileExists(atPath: tempOnly.path))

        // 대조군: photo.jpg와 meta.json이 둘 다 있는 폴더
        let controlDirectory = UploadQueueDirectory()
        defer { controlDirectory.tearDown() }
        let writer = UploadQueueHarness(directory: controlDirectory)
        let meta = try await writer.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        let completeFolder = await writer.queue.photoDirectory(key: meta.key)

        let reopened = writer.reopened()

        #expect(await reopened.queue.items().map(\.key) == [meta.key])
        #expect(fileManager.fileExists(atPath: completeFolder.appendingPathComponent("photo.jpg").path))
        #expect(fileManager.fileExists(atPath: completeFolder.appendingPathComponent("meta.json").path))
    }

    @Test("CAP-04 V37 큐 폴더와 파일 → 파일 보호 completeUntilFirstUserAuthentication, 백업 제외 속성 켜짐")
    func photosAreProtectedAndExcludedFromBackup() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)

        let meta = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)

        let photoDirectory = await harness.queue.photoDirectory(key: meta.key)
        let photoFile = photoDirectory.appendingPathComponent("photo.jpg")
        let metaFile = photoDirectory.appendingPathComponent("meta.json")
        // 시뮬레이터의 attributesOfItem은 .protectionKey를 비워 주므로 URLResourceValues로 읽는다(testing.md Known pitfalls)
        for file in [photoFile, metaFile] {
            let protection = try file.resourceValues(forKeys: [.fileProtectionKey]).fileProtection
            #expect(protection == .completeUntilFirstUserAuthentication, "\(file.lastPathComponent)")
        }
        let photosFolder = directory.url.appendingPathComponent("Photos", isDirectory: true)
        let backup = try photosFolder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        #expect(backup == true)
    }

    @Test("CAP-05 V44 pendingCount → captured·registered·put 수, uploaded는 세지 않음")
    func pendingCountSkipsUploaded() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let before = UploadQueueHarness(directory: directory)
        let captured = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        let registered = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8)
        let put = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 3, blurScore: 0.8)
        let uploaded = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 4, blurScore: 0.8)
        before.api.failRegister(key: captured.key, with: UploadQueueFixtures.offline)
        await before.queue.trigger()
        await before.finishUpload(key: uploaded.key, succeeded: true)
        let registeredDirectory = await before.queue.photoDirectory(key: registered.key)
        try UploadQueueFixtures.rewriteState(in: registeredDirectory, to: "registered")

        let after = before.reopened()

        let states = Dictionary(uniqueKeysWithValues: await after.queue.items().map { ($0.key, $0.state) })
        try #require(
            states == [captured.key: .captured, registered.key: .registered, put.key: .put, uploaded.key: .uploaded])
        #expect(await after.queue.pendingCount() == 3)
    }

    @Test(
        "CAP-04 V67 put 단계에서 UploadQueue를 새로 만든 뒤 가짜 백그라운드 전송이 끝을 알림 → uploaded 1번, state uploaded. 대조군: 실패를 알림 → uploaded 0번, 같은 키로 등록 1번"
    )
    func reopenedQueueHandlesBackgroundFinish() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let before = UploadQueueHarness(directory: directory)
        let succeeds = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        let fails = try await before.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 2, blurScore: 0.8)
        await before.queue.trigger()
        let photoId = try #require(await before.item(succeeds.key)?.photoId)

        // 앱 다시 열기: 두 PUT 모두 시스템에서 아직 돈다
        let after = before.reopened(uploader: FakeBackgroundUploader(uploading: [succeeds.key, fails.key]))
        await after.queue.trigger()

        #expect(after.api.uploadedCalls.isEmpty)
        #expect(after.api.registerCalls.isEmpty)
        #expect(after.uploader.starts.isEmpty)

        await after.finishUpload(key: succeeds.key, succeeded: true)

        #expect(after.api.uploadedCalls == [photoId])
        #expect(await after.item(succeeds.key)?.state == .uploaded)
        let succeedsDirectory = await after.queue.photoDirectory(key: succeeds.key)
        #expect(UploadQueueFixtures.stateOnDisk(in: succeedsDirectory) == "uploaded")

        // 대조군: 실패를 알림
        await after.finishUpload(key: fails.key, succeeded: false)

        #expect(after.api.uploadedCalls == [photoId])
        #expect(after.api.registerCalls.map(\.idempotencyKey) == [fails.key])
    }

    @Test("CAP-05 V68 독서 끝(200 done) 뒤 큐의 captured 1장 → 등록 경로의 sessionId가 그 세션, 201 → registered")
    func capturedPhotoOfEndedSessionStillRegisters() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let registration = UploadQueueFixtures.registration(photoId: "ph_v68", number: 1)
        harness.api.scriptRegister(.failure(UploadQueueFixtures.offline), .success(registration))
        let meta = try await harness.queue.enqueue(
            sessionId: "se_done", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await harness.queue.trigger()
        #expect(await harness.item(meta.key)?.state == .captured)

        // 독서가 끝난 뒤(서버 done) 연결이 돌아옴
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.map(\.sessionId) == ["se_done", "se_done"])
        let item = try #require(await harness.item(meta.key))
        #expect(item.photoId == "ph_v68")
        // 201 뒤 같은 돌기에서 PUT까지 가므로 registered를 지나 put일 수 있다
        #expect(item.state == .registered || item.state == .put)
        #expect(harness.uploader.starts.map(\.url) == [registration.uploadUrl])
    }

    @Test("CAP-05 V70 등록이 500, 트리거 1번 → 그 사진 등록 시도 1번(되풀이 없음). 대조군: 연결 복구 알림 → 1번 더")
    func serverErrorTriesOncePerTrigger() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadQueueHarness(directory: directory)
        let meta = try await harness.queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        harness.api.failRegister(key: meta.key, with: UploadQueueFixtures.serverError)

        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 1)
        #expect(await harness.item(meta.key)?.state == .captured)

        // 대조군: 연결 복구 알림
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.map(\.idempotencyKey) == [meta.key, meta.key])
        #expect(await harness.item(meta.key)?.state == .captured)
    }
}
