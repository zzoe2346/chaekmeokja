"""생성 이미지에서 배경을 떼고 책(전경)만 투명 PNG로 남긴다.

1. 가장자리 색으로 배경색을 잡는다.
2. 배경색과 가까운 픽셀 중 가장자리에 이어진 덩어리만 배경으로 본다
   (책 안의 크림색 책장은 초록 테두리로 막혀 있어 남는다).
3. 남은 전경 중 가장 큰 덩어리(책)만 남긴다. 워터마크 같은 작은 섬은 지워진다.
4. 경계는 배경과의 색 차이로 부드러운 알파를 주고, 경계 픽셀 색은 가장 가까운
   안쪽 픽셀 색으로 바꿔 어두운 바탕에서 크림색 테두리가 비치지 않게 한다.

쓰는 법: python3 cutout.py <입력.png> <출력.png>
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

src, dst = sys.argv[1], sys.argv[2]
rgb = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
h, w, _ = rgb.shape

border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
bg = np.median(border, axis=0)
dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))

LOW, HIGH = 14.0, 40.0  # 이 아래는 배경, 이 위는 전경, 사이는 경계

near_bg = dist < HIGH
labels, _ = ndimage.label(near_bg)
edge_labels = np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))
edge_labels = edge_labels[edge_labels != 0]
bg_region = np.isin(labels, edge_labels)

fg = ~bg_region
fg_labels, n = ndimage.label(fg)
sizes = ndimage.sum(fg, fg_labels, index=range(1, n + 1))
keep = 1 + int(np.argmax(sizes))
book = fg_labels == keep
book = ndimage.binary_fill_holes(book)

# 경계: 바깥 테두리 안팎 3px 띠에서 픽셀을 "배경색과 안쪽 색의 섞임"으로 보고
# 알파 = |픽셀-배경| / |안쪽색-배경|, 색 = 안쪽 색
inner = ndimage.binary_erosion(book, iterations=3)
ring = ndimage.binary_dilation(book, iterations=2) & ~inner
_, (iy, ix) = ndimage.distance_transform_edt(~inner, return_indices=True)
inner_rgb = rgb[iy, ix]
num = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
den = np.sqrt(((inner_rgb - bg) ** 2).sum(axis=2)) + 1e-3

alpha = np.zeros((h, w), np.float32)
alpha[inner] = 1.0
alpha[ring] = np.clip(num[ring] / den[ring], 0, 1)
alpha[ring & bg_region & (dist < LOW)] = 0.0

out_rgb = rgb.copy()
out_rgb[ring] = inner_rgb[ring]

out = np.dstack([out_rgb, alpha * 255]).clip(0, 255).astype(np.uint8)
Image.fromarray(out).save(dst)
ys, xs = np.nonzero(alpha > 0)
print(f"bg={bg.round(1).tolist()} parts={n} bbox=({xs.min()},{ys.min()})-({xs.max()},{ys.max()})")
