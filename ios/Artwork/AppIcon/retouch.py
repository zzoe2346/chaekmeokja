"""cutout.py로 오려 낸 책 PNG를 손본다. 결과를 split.swift로 나눠 AppIcon.icon 레이어를 만든다.

1. fill_pages: 오른쪽 책장 띠를 종이색으로 채운다. 원본은 이 띠 아래 끝이 배경과 이어져 있어 오려 낼 때 함께 지워진다.
2. fix_mint: 한 입 자국 아래 민트색 쐐기를 종이색으로 바꾼다.
3. fix_top_tint: 위쪽 책장 띠가 한 입 자국과 만나는 곳의 연두빛 삼각형을 종이색에 맞춘다.
4. clean_edges: 초록과 종이가 만나는 경계의 흰 줄과 색 틀어짐을 지우고, 종이 면을 한 색으로 맞춘다.

쓰는 법: python3 retouch.py <source-a2.png> <cutout 결과.png> <book.png>
좌표는 1024px 원본 A2 기준이다.
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage


def project(rgb, start, end):
    """색을 start → end 한 줄 위에 투영한 비율 t(0~1)."""
    ab = end - start
    return np.clip(((rgb - start) * ab).sum(-1) / ((ab * ab).sum(-1) + 1e-6), 0, 1)


def smoothstep(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def fill_pages(rgb, a, page):
    """줄마다 앞표지 오른쪽 끝과 뒤표지 띠 사이 빈칸을 종이색으로 채운다. a는 0~1."""
    x0, x1, y0, y1 = 720, 810, 380, 860
    fill = np.zeros_like(a, bool)
    for y in range(y0, y1):
        row = a[y, x0:x1] > 0.5
        if not row[0]:
            continue                       # 앞표지가 없는 줄
        i = np.argmin(row)
        if row[i]:
            continue
        rest = np.nonzero(row[i:])[0]
        if rest.size == 0:
            continue                       # 오른쪽에 뒤표지 띠가 없는 줄
        fill[y, x0 + i - 1:x0 + i + rest[0] + 1] = True
    w = fill & (a < 1)
    rgb[w] = rgb[w] * a[w][:, None] + page * (1 - a[w][:, None])
    a[w] = 1


def fix_mint(rgb, page):
    """민트 쐐기 주변을 앞표지 초록 ↔ 종이색 줄 위로 옮긴다. 뒤표지 테두리는 그대로."""
    front = np.median(rgb[600:610, 400:420].reshape(-1, 3), axis=0)
    back = np.median(rgb[600:610, 778:788].reshape(-1, 3), axis=0)
    sub = rgb[385:470, 700:790]
    r, g, b = sub[..., 0], sub[..., 1], sub[..., 2]
    zone = ndimage.binary_dilation((g > 150) & (g - r > 30) & (b < g), iterations=6)
    zone &= np.sqrt(((sub - back) ** 2).sum(-1)) > 45
    t = smoothstep((project(sub, front, page) - 0.2) / 0.25)
    sub[zone] = (front + t[..., None] * (page - front))[zone]


def fix_top_tint(rgb, a, page):
    """연두빛 삼각형을 위쪽 테두리 초록 ↔ 종이색 줄 위로 옮기고, 밝은 쪽은 종이색까지 올린다."""
    edge = np.median(rgb[190:198, 470:500].reshape(-1, 3), axis=0)
    sub = rgb[196:250, 515:600]
    t = project(sub, edge, page)
    zone = (t > 0.3) & (a[196:250, 515:600] > 0)
    t = t + (1 - t) * smoothstep((t - 0.6) / 0.25)
    sub[zone] = (edge + t[..., None] * (page - edge))[zone]


def clean_edges(rgb, a, page):
    """종이 쪽 픽셀을 가장 가까운 초록 ↔ 종이색 줄 위로 옮긴다. a는 0~1."""
    # 책 안쪽에 남은 반투명 픽셀은 불투명으로 메운다
    lab, _ = ndimage.label(a < 0.5)
    ids = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    outside = np.isin(lab, ids[ids != 0])
    a[~ndimage.binary_dilation(outside, iterations=2)] = 1

    green = (rgb[..., 0] < 120) & (a > 0)
    d, (iy, ix) = ndimage.distance_transform_edt(~green, return_indices=True)
    g = rgb[iy, ix]
    t = project(rgb, g, page)
    t = t + (1 - t) * smoothstep((t - 0.8) / 0.15)   # 거의 종이면 종이색으로
    t[d > 3] = 1                                       # 초록에서 먼 곳은 종이 면
    t[ndimage.binary_dilation(a < 0.5, iterations=2)] = 0  # 바깥 윤곽은 모두 초록 테두리
    target = (~green) & (a > 0)
    rgb[target] = (g + t[..., None] * (page - g))[target]


def main():
    src, cut, dst = sys.argv[1:4]
    orig = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
    im = np.asarray(Image.open(cut).convert("RGBA")).astype(np.float32)
    rgb, a = im[..., :3].copy(), im[..., 3] / 255

    page = np.median(orig[598:602, 745:765].reshape(-1, 3), axis=0)  # 오른쪽 책장 띠 가운데
    fill_pages(rgb, a, page)
    fix_mint(rgb, page)
    top_page = np.median(rgb[214:226, 470:500].reshape(-1, 3), axis=0)  # 위쪽 책장 띠
    fix_top_tint(rgb, a, top_page)
    clean_edges(rgb, a, top_page)

    out = np.dstack([rgb, a * 255]).clip(0, 255).round().astype(np.uint8)
    Image.fromarray(out).save(dst)
    print("page", top_page.round().tolist())


if __name__ == "__main__":
    main()
