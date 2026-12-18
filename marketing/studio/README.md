# 앱스토어 미리보기 영상

Remotion으로 만드는 "인생문장" 앱스토어 미리보기 영상(886x1920, 30fps, 21초, 소리 없는 AAC 트랙)이다.

## 만들기

```bash
npm install
npm run render   # out/preview.mp4
npm run studio   # 미리 보기
```

- 장면 문구와 첫 장면 종이의 문장은 `copy/ko.json`, 장면과 움직임은 `src/Preview.tsx`.
- 폰 화면은 `public/rec-*.mp4`(시뮬레이터 녹화를 30fps로 바꾼 것)와 `public/wrap-end.png`다.

## 다시 녹화하기

앱 화면에 실제 책 제목과 문장이 나오지 않게, Debug 앱을 `-promo`로 연다(`ios/Chaekmeokja/DebugOnly/Fakes/PromoFakes.swift`, 지어낸 책과 문장).

1. Debug 앱을 빌드해 시뮬레이터에 깐다. 상태 막대는 `xcrun simctl status_bar <sim> override --time 9:41 ...`, 안내 풍선은 `defaults write com.chaekmeokja.app.dev coachMark.<review|scan|shelf|shorts|bookAdd|capturePick> -bool YES`로 끈다.
2. 화면마다 연다.
   - `-screen capture -state pickFinding -promo` → `finding`
   - `-screen capture -state pickChoosing -promo` → `pick`(AI 추천 체크)
   - `-screen reading -state fullFlow -promo` → `flow`(독서 끝, 별, 체크, 다음 사진, 별, 마치기)
   - `-screen highlights -promo` → `shorts`(두 번 넘기고 좋아요)
3. `xcrun simctl io <sim> recordVideo --codec=h264 --force rec/<이름>.mp4`로 녹화하고 `kill -INT`로 멈춘다.
4. `ffmpeg -i rec/<이름>.mp4 -vf fps=30 -c:v libx264 -crf 16 -pix_fmt yuv420p -an public/rec-<이름>.mp4`
5. 탭 시각은 `ffmpeg -i rec/flow.mp4 -vf "select='gt(scene,0.0005)',showinfo" -f null -`로 찾아 `src/Preview.tsx`의 `PHONE_SCENES`(`at`, `touches`)에 맞춘다.
