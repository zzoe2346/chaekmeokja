"""사진 바이트 → 바로 세운 RGB 이미지.

앱은 JPEG을 올린다. 휴대폰 사진은 픽셀을 돌리지 않고 EXIF에 방향만 적는 일이 많아, 먼저 EXIF대로 세운다.
"""

from __future__ import annotations

import io
from dataclasses import dataclass

import numpy as np
from PIL import Image, ImageOps


@dataclass(frozen=True)
class Box:
    """이미지 크기에 대한 비율(0~1) 좌표. 원점은 왼쪽 위."""

    x: float
    y: float
    w: float
    h: float

    @property
    def right(self) -> float:
        return self.x + self.w

    @property
    def bottom(self) -> float:
        return self.y + self.h

    @staticmethod
    def union(boxes: list[Box]) -> Box:
        x0 = min(b.x for b in boxes)
        y0 = min(b.y for b in boxes)
        x1 = max(b.right for b in boxes)
        y1 = max(b.bottom for b in boxes)
        return Box(x0, y0, x1 - x0, y1 - y0)

    def to_dict(self) -> dict:
        return {"x": round(self.x, 4), "y": round(self.y, 4), "w": round(self.w, 4), "h": round(self.h, 4)}

    def pixels(self, width: int, height: int) -> tuple[int, int, int, int]:
        """(x0, y0, x1, y1) 픽셀. 이미지 밖은 자른다."""
        x0 = min(max(int(self.x * width), 0), width)
        y0 = min(max(int(self.y * height), 0), height)
        x1 = min(max(int(round(self.right * width)), 0), width)
        y1 = min(max(int(round(self.bottom * height)), 0), height)
        return x0, y0, x1, y1


class Page:
    """세운 사진 한 장."""

    def __init__(self, image: Image.Image):
        self.image = image

    @classmethod
    def from_bytes(cls, data: bytes) -> Page:
        with Image.open(io.BytesIO(data)) as raw:
            upright = ImageOps.exif_transpose(raw)
            return cls(upright.convert("RGB"))

    @property
    def width(self) -> int:
        return self.image.width

    @property
    def height(self) -> int:
        return self.image.height

    def rgb(self) -> np.ndarray:
        return np.asarray(self.image)

    def jpeg(self, max_edge: int | None = None, quality: int = 90) -> bytes:
        """JPEG 바이트. `max_edge`를 주면 긴 변을 그 크기로 줄인다."""
        image = self.image
        if max_edge is not None and max(image.size) > max_edge:
            scale = max_edge / max(image.size)
            image = image.resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
        out = io.BytesIO()
        image.save(out, "JPEG", quality=quality)
        return out.getvalue()
