"""사진 저장소(S3 API, ADR 0018). 앱이 presigned URL로 올린 사진을 `storage_key`로 읽는다."""

from __future__ import annotations

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

from chaekmeokja_worker.config import Settings


class StorageFailed(Exception):
    """사진을 읽지 못함. args[0]은 실패 종류(`last_error`)뿐이다. S3 메시지(키·주소가 실릴 수 있다)는 담지 않는다."""

    @property
    def kind(self) -> str:
        return self.args[0]


_NOT_FOUND = {"404", "NoSuchKey", "NotFound"}


class PhotoStorage:
    def __init__(self, settings: Settings):
        self._bucket = settings.s3_bucket
        self._max_bytes = settings.photo_max_bytes
        self._client = boto3.client(
            "s3",
            endpoint_url=settings.s3_endpoint,
            aws_access_key_id=settings.s3_access_key,
            aws_secret_access_key=settings.s3_secret_key,
            region_name=settings.s3_region,
            config=Config(
                s3={"addressing_style": "path"},
                connect_timeout=settings.storage_timeout_seconds,
                read_timeout=settings.storage_timeout_seconds,
                # 재시도는 큐가 한다(WRK-03)
                retries={"total_max_attempts": 1},
            ),
        )

    def get(self, key: str) -> bytes:
        """`key`의 바이트. 받기 전에 HEAD의 크기로 상한을 본다(위험: 자원소모)."""
        try:
            size = self._client.head_object(Bucket=self._bucket, Key=key)["ContentLength"]
            if size > self._max_bytes:
                raise StorageFailed("too_large")
            body = self._client.get_object(Bucket=self._bucket, Key=key)["Body"]
            # HEAD와 GET 사이에 바뀌어도 상한보다 많이 받지 않는다
            data = body.read(self._max_bytes + 1)
        except ClientError as e:
            code = str(e.response.get("Error", {}).get("Code", ""))
            raise StorageFailed("storage_not_found" if code in _NOT_FOUND else "storage_error") from None
        except StorageFailed:
            raise
        except (BotoCoreError, KeyError, TypeError, ValueError):
            # 연결·시간 초과·응답 모양이 다름(ContentLength 없음 등)
            raise StorageFailed("storage_error") from None
        if len(data) > self._max_bytes:
            raise StorageFailed("too_large")
        return data
