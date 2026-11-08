"""테스트가 SeaweedFS(S3 API)에 사진을 올리는 도우미와, 워커가 그 저장소를 보게 하는 설정 값."""

from __future__ import annotations

import boto3
from botocore.config import Config


def s3_env(s3) -> dict[str, str]:
    """워커 설정을 실제 저장소 컨테이너로 돌리는 환경 변수(`make_settings` 덮어쓰기)."""
    return {
        "S3_ENDPOINT": s3.endpoint,
        "S3_BUCKET": s3.bucket,
        "S3_ACCESS_KEY": s3.access_key,
        "S3_SECRET_KEY": s3.secret_key,
        "S3_REGION": s3.region,
    }


def put_photo(s3, key: str, data: bytes) -> None:
    """`key`에 바이트를 올린다."""
    client = boto3.client(
        "s3",
        endpoint_url=s3.endpoint,
        aws_access_key_id=s3.access_key,
        aws_secret_access_key=s3.secret_key,
        region_name=s3.region,
        config=Config(s3={"addressing_style": "path"}),
    )
    client.put_object(Bucket=s3.bucket, Key=key, Body=data)
