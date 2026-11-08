"""사진 저장소(S3 API, ADR 0018). 앱이 presigned URL로 올린 사진을 `storage_key`로 읽는다."""

from __future__ import annotations

import boto3
from botocore.config import Config

from chaekmeokja_worker.config import Settings


class PhotoStorage:
    def __init__(self, settings: Settings):
        self._bucket = settings.s3_bucket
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
        response = self._client.get_object(Bucket=self._bucket, Key=key)
        return response["Body"].read()
