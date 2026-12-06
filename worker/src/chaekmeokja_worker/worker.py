"""작업 하나 처리: 가져가기 → 종류별 처리(트랜잭션 밖) → 완료 쓰기."""

from __future__ import annotations

import logging
import time

from chaekmeokja_worker.analysis.llm import RANK_PROMPT_VERSION, Llm, LlmFailed
from chaekmeokja_worker.analyzer import AnalysisFailed, run_in_child
from chaekmeokja_worker.config import Settings
from chaekmeokja_worker.embedder import Embedder, EmbedFailed
from chaekmeokja_worker.jobs import ANALYZE_PHOTO, EMBED_HIGHLIGHT, RANK_PHOTO, ClaimedJob, JobQueue
from chaekmeokja_worker.storage import PhotoStorage, StorageFailed

# 작업 ID, 종류, 사진·문장 ID, 시도 번호, 실패 종류, 걸린 ms만 남긴다. 사진 바이트·문장 글·예외 메시지는 남기지 않는다
log = logging.getLogger("chaekmeokja_worker")


class Worker:
    def __init__(self, settings: Settings, queue: JobQueue, llm: Llm | None = None):
        self._settings = settings
        self._queue = queue
        self._storage = PhotoStorage(settings)
        self._embedder = Embedder(settings)
        # 추천 순위(rank_photo). 키는 분석 자식과 같은 환경 변수(`ANTHROPIC_API_KEY`)에서 읽는다
        self._llm = llm if llm is not None else Llm()

    def process_one(self) -> bool:
        """가져갈 작업이 있으면 하나 처리하고 True, 없으면 False."""
        job = self._queue.claim()
        if job is None:
            return False
        started = time.monotonic()
        written, error = False, None
        try:
            if job.job_type == ANALYZE_PHOTO:
                written = self._analyze(job)
            elif job.job_type == EMBED_HIGHLIGHT:
                written = self._embed(job)
            elif job.job_type == RANK_PHOTO:
                written = self._rank(job)
        except (AnalysisFailed, StorageFailed, EmbedFailed, LlmFailed) as failure:
            # 실패 종류만 쓴다. 예외 메시지는 쓰지도 남기지도 않는다(위험: 데이터노출)
            error = failure.kind
            written = self._queue.fail(job, error)
        # written=False: 다른 워커가 다시 가져갔거나 작업 행이 지워져 아무것도 쓰지 않음
        log.info(
            "job finished id=%s type=%s attempts=%s image_id=%s highlight_id=%s error=%s written=%s ms=%d",
            job.id,
            job.job_type,
            job.attempts,
            job.image_id,
            job.highlight_id,
            error,
            written,
            (time.monotonic() - started) * 1000,
        )
        return True

    def _analyze(self, job: ClaimedJob) -> bool:
        image = self._storage.get(job.storage_key)
        result = run_in_child(
            self._settings.analyzer,
            image,
            self._settings.analyze_timeout_seconds,
            client_ocr=job.client_ocr,
            vision_fallback=self._settings.vision_fallback,
        )
        # 종류만 남긴다. 기기 OCR의 글·단어·좌표는 남기지 않는다(위험: 데이터노출)
        log.info(
            "analysis ocr image_id=%s client_ocr=%s ocr=%s", job.image_id, result.client_ocr_status, result.ocr_engine
        )
        return self._queue.complete_analyze(job, result)

    def _rank(self, job: ClaimedJob) -> bool:
        """사진의 문장 글로 추천 순위를 고른다. 문장이 없거나(다시 찍기로 지워짐) 키가 없으면 순위 없이 끝낸다."""
        if not job.texts or not self._llm.available:
            return self._queue.complete_rank(job, [])
        # 글만 보낸다. 표시 정보는 주지 않는다(ADR 0007)
        ranks = self._llm.rank(list(job.texts))
        return self._queue.complete_rank(job, ranks, RANK_PROMPT_VERSION)

    def _embed(self, job: ClaimedJob) -> bool:
        # 가져갈 때 지워져 있었으면 부르지 않는다. 지운 문장의 글이 밖으로 나가지 않게
        if job.deleted or job.text is None:
            return self._queue.complete_embed(job, None)
        vector = self._embedder.embed(job.text)
        return self._queue.complete_embed(job, vector, self._embedder.model)
