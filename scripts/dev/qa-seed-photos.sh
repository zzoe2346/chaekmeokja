#!/usr/bin/env bash
# QA 시드(qa-seed.sql)의 사진 8장을 로컬 SeaweedFS에 올린다. 실제 사진이 아니라 만들어 낸 "책 쪽" 그림(종이색 + 글줄 막대 + 형광펜 띠)이다.
# 키는 서버와 같은 모양 photos/<ph_…>.jpg. 저장소 키는 S3_* 환경 변수, 없으면 application.yml의 개발 기본값.
# macOS 전용(sips로 JPEG 변환).
set -euo pipefail

ENDPOINT="${S3_ENDPOINT:-http://localhost:${S3_PORT:-8333}}"
BUCKET="${S3_BUCKET:-chaekmeokja-photos}"
REGION="${S3_REGION:-us-east-1}"
ACCESS="${S3_ACCESS_KEY:-chaekmeokja}"
SECRET="${S3_SECRET_KEY:-chaekmeokja-secret}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

python3 -I - "$work" <<'PY'
import struct, sys, zlib

out = sys.argv[1]
W, H = 900, 1200

def png(path, rows):
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 6)))
        f.write(chunk(b"IEND", b""))

for n in range(1, 9):
    paper = (246 - n, 240 - n * 2, 226 - n)
    ink = (70, 66, 60)
    mark = (250, 226, 120) if n % 2 else (150, 205, 240)
    rows = []
    line_h, top = 46, 120
    marked = {3 + n % 4, 4 + n % 4, 12 + n % 3}
    for y in range(H):
        row = bytearray(paper * W)
        k, off = divmod(y - top, line_h)
        if 0 <= k < 22 and y >= top:
            if k in marked and 2 <= off < 30:
                for x in range(80, 820):
                    row[x * 3:x * 3 + 3] = bytes(mark)
            if 10 <= off < 22:
                end = 820 - ((k * 37 + n * 11) % 160 if k % 5 == 4 else 0)
                x = 80
                while x < end:
                    w = 18 + (x * 7 + k * 13 + n) % 40
                    for xx in range(x, min(x + w, end)):
                        row[xx * 3:xx * 3 + 3] = bytes(ink)
                    x += w + 10
        if 1110 <= y < 1122:  # 쪽 번호 자리
            for x in range(430, 470):
                row[x * 3:x * 3 + 3] = bytes(ink)
        rows.append(row)
    png(f"{out}/{n}.png", rows)
PY

for n in 1 2 3 4 5 6 7 8; do
  id="ph_QaSeed$(printf '%014d' "$n")"
  sips -s format jpeg -s formatOptions 80 "$work/$n.png" --out "$work/$n.jpg" >/dev/null
  code=$(curl -s -o /dev/null -w '%{http_code}' --aws-sigv4 "aws:amz:${REGION}:s3" --user "${ACCESS}:${SECRET}" \
    -H 'Content-Type: image/jpeg' -T "$work/$n.jpg" "${ENDPOINT}/${BUCKET}/photos/${id}.jpg")
  echo "photos/${id}.jpg $(stat -f%z "$work/$n.jpg")B → ${code}"
  [ "$code" = 200 ] || exit 1
done
