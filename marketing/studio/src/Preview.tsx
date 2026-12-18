import React from "react";
import { AbsoluteFill, Easing, Img, OffthreadVideo, Sequence, interpolate, staticFile, useCurrentFrame } from "remotion";
import { loadFont as loadSerif } from "@remotion/google-fonts/NotoSerifKR";
import { loadFont as loadSans } from "@remotion/google-fonts/NotoSansKR";
import copy from "../copy/ko.json";

// The app sets highlights and big titles in a Myeongjo serif; Noto Serif KR is the closest web font.
const SERIF = loadSerif("normal", { weights: ["400", "600", "900"] }).fontFamily;
const SANS = loadSans("normal", { weights: ["400", "500", "700"] }).fontFamily;

const W = 886;
const H = 1920;

// App colors (DesignSystem DSShare).
const C = {
  green: "#2F6B4F",
  greenDeep: "#1F4A36",
  greenLight: "#A9C9B6",
  paper: "#F7F4EA",
  ink: "#17201B",
  star: "#F2C94C",
};

// Scene lengths in frames (30 fps). The phone scenes reuse one phone; only the screen and the camera change.
const LEN = { hook: 75, snap: 75, capture: 90, review: 120, shorts: 95, wrap: 105, end: 75 } as const;
type SceneId = keyof typeof LEN;
const ORDER: SceneId[] = ["hook", "snap", "capture", "review", "shorts", "wrap", "end"];
const START = ORDER.reduce(
  (acc, id, i) => ({ ...acc, [id]: i === 0 ? 0 : acc[ORDER[i - 1]] + LEN[ORDER[i - 1]] }),
  {} as Record<SceneId, number>,
);
export const TOTAL = ORDER.reduce((n, id) => n + LEN[id], 0);

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const ease = Easing.bezier(0.22, 1, 0.36, 1);
const inOut = Easing.bezier(0.65, 0, 0.35, 1);
const tween = (f: number, a: number, b: number, from = 0, to = 1, e = ease) =>
  interpolate(f, [a, b], [from, to], { ...clamp, easing: e });

// ---------------------------------------------------------------------------------------------------------------
// Background

const Background: React.FC = () => {
  const f = useCurrentFrame();
  const drift = Math.sin(f / 90) * 4;
  return (
    <AbsoluteFill style={{ background: C.greenDeep }}>
      <AbsoluteFill
        style={{
          background: `radial-gradient(75% 45% at 50% ${62 + drift}%, rgba(111,191,149,0.30), rgba(111,191,149,0) 70%),
            radial-gradient(60% 30% at 20% 4%, rgba(247,244,234,0.12), transparent 70%),
            linear-gradient(180deg, rgba(0,0,0,0) 60%, rgba(6,20,14,0.55) 100%)`,
        }}
      />
      <Grain />
    </AbsoluteFill>
  );
};

const Grain: React.FC<{ opacity?: number }> = ({ opacity = 0.07 }) => (
  <AbsoluteFill style={{ opacity, mixBlendMode: "overlay" }}>
    <svg width={W} height={H}>
      <filter id="grain">
        <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" stitchTiles="stitch" />
        <feColorMatrix type="saturate" values="0" />
      </filter>
      <rect width="100%" height="100%" filter="url(#grain)" />
    </svg>
  </AbsoluteFill>
);

// ---------------------------------------------------------------------------------------------------------------
// Captions

/** "[word]" in a caption line gets a highlighter swipe; the word turns to ink as the marker passes. */
const parse = (line: string) => line.split(/(\[[^\]]+\])/).filter(Boolean).map((t) => (t.startsWith("[") ? { kw: true, t: t.slice(1, -1) } : { kw: false, t }));

const Caption: React.FC<{ id: Exclude<SceneId, "end"> }> = ({ id }) => {
  const f = useCurrentFrame() - START[id];
  const len = LEN[id];
  if (f < 0 || f >= len) return null;
  const scene = copy.scenes[id] as { title: string[]; sub?: string };
  const out = tween(f, len - 6, len, 1, 0, Easing.in(Easing.cubic));
  const lift = tween(f, len - 6, len, 0, 1, Easing.in(Easing.cubic));
  return (
    <div style={{ position: "absolute", left: 0, right: 0, top: 140, textAlign: "center", opacity: out, transform: `translateY(${-lift * 30}px)` }}>
      {scene.title.map((line, i) => {
        const k = tween(f, 1 + i * 3, 11 + i * 3, 0, 1, Easing.bezier(0.16, 1, 0.3, 1));
        return (
          <div
            key={i}
            style={{
              fontFamily: SERIF,
              fontWeight: 900,
              fontSize: 74,
              lineHeight: 1.3,
              letterSpacing: -2,
              color: "#fff",
              opacity: k,
              transform: `translateY(${(1 - k) * 46}px) scale(${0.96 + 0.04 * k})`,
            }}
          >
            {parse(line).map((part, j) => {
              if (!part.kw) return <span key={j}>{part.t}</span>;
              const m = tween(f, 8 + i * 3, 18 + i * 3, 0, 1, Easing.bezier(0.3, 0, 0.2, 1));
              return (
                <span key={j} style={{ position: "relative", display: "inline-block", padding: "0 10px", margin: "0 -4px" }}>
                  <span
                    style={{
                      position: "absolute",
                      left: 0,
                      top: "18%",
                      height: "70%",
                      width: `${m * 100}%`,
                      borderRadius: "8px 12px 10px 6px",
                      background: "#D7F15A",
                      transform: "rotate(-1.2deg)",
                    }}
                  />
                  <span style={{ position: "relative", color: m > 0.55 ? C.ink : "#fff" }}>{part.t}</span>
                </span>
              );
            })}
          </div>
        );
      })}
      {scene.sub ? (
        <div style={{ marginTop: 18, fontFamily: SANS, fontWeight: 500, fontSize: 31, color: "rgba(255,255,255,0.74)", opacity: tween(f, 10, 22) }}>
          {scene.sub}
        </div>
      ) : null}
    </div>
  );
};

// ---------------------------------------------------------------------------------------------------------------
// Hook and snap: a paper page gets a pencil underline and a highlighter stroke, the shutter clicks, both marks
// are picked at once and jump off the page as cards.

const PAGE = { w: 780, h: 1150, left: (W - 780) / 2, top: 470 };
const LINE = { top: 150, h: 112, left: 64, size: 42 };
type Mark = { kind: "underline" | "highlight"; lines: number[]; at: number };
const MARKS = copy.page.marks as Mark[];
/** Rough line width: Korean glyphs are about one em wide, spaces and punctuation narrower. */
const lineWidth = (t: string) =>
  [...t].reduce((w, ch) => w + (/[가-힣]/.test(ch) ? 0.96 : ch === " " ? 0.3 : 0.42), 0) * LINE.size;
const lineTop = (i: number) => LINE.top + i * LINE.h;

const markBox = (m: Mark) => {
  const top = lineTop(m.lines[0]) + 14;
  const bottom = lineTop(m.lines[m.lines.length - 1]) + LINE.h - 6;
  const width = Math.max(...m.lines.map((i) => lineWidth(copy.page.lines[i])));
  return { x: LINE.left - 18, y: top, w: width + 36, h: bottom - top };
};

/** Frames of the snap scene, local. */
const SNAP = { corners: [0, 7], shutter: 8, picked: [15, 25], lift: [32, 54] } as const;

const Page: React.FC = () => {
  const g = useCurrentFrame();
  const sf = g - START.snap;
  if (sf >= LEN.snap) return null;
  const enter = tween(g, 0, 14, 0, 1, Easing.bezier(0.16, 1, 0.3, 1));
  const shot = sf >= SNAP.shutter + 3; // captured: the page sits like a photo
  const settle = tween(sf, SNAP.shutter + 3, SNAP.shutter + 12);
  const dim = tween(sf, SNAP.picked[0], SNAP.picked[1]);
  const leave = tween(sf, SNAP.lift[0] + 4, SNAP.lift[1] + 8, 0, 1, inOut);
  const lifted = sf >= SNAP.lift[0];
  const rot = interpolate(enter, [0, 1], [-5, -1.2]) * (1 - tween(sf, 0, 8));
  return (
    <div
      style={{
        position: "absolute",
        left: PAGE.left,
        top: PAGE.top,
        width: PAGE.w,
        height: PAGE.h,
        transformOrigin: "50% 45%",
        transform: `translateY(${(1 - enter) * 220 + leave * 260}px) rotate(${rot}deg) scale(${(1.08 - 0.08 * enter) * (1 - settle * 0.03) * (1 - leave * 0.12)})`,
        opacity: enter * (1 - leave),
        filter: `blur(${leave * 10}px)`,
      }}
    >
      <div
        style={{
          position: "absolute",
          inset: shot ? -14 * settle : 0,
          borderRadius: 12,
          background: "#fff",
          opacity: settle,
        }}
      />
      <div
        style={{
          position: "absolute",
          inset: 0,
          borderRadius: 8,
          background: `linear-gradient(100deg, #e6e0d0 0%, ${C.paper} 9%, #fbf9f2 55%, #efe9db 100%)`,
          boxShadow: "0 70px 140px rgba(0,0,0,0.5), 0 12px 30px rgba(0,0,0,0.25)",
        }}
      />
      <Grain opacity={0.18} />
      {/* highlighter under the text, multiplied like real ink */}
      {MARKS.filter((m) => m.kind === "highlight").map((m, mi) =>
        m.lines.map((li, j) => {
          const k = tween(g, m.at + j * 7, m.at + j * 7 + 9, 0, 1, Easing.bezier(0.3, 0, 0.2, 1));
          const w = lineWidth(copy.page.lines[li]) + 16;
          return (
            <div
              key={`${mi}-${li}`}
              style={{
                position: "absolute",
                left: LINE.left - 8,
                top: lineTop(li) + 30,
                width: w * k,
                height: 56,
                borderRadius: "6px 10px 8px 5px",
                background: "linear-gradient(180deg, rgba(222,243,84,0.82), rgba(205,236,70,0.9))",
                mixBlendMode: "multiply",
                transform: `rotate(${-0.5 + j * 0.4}deg)`,
                opacity: lifted ? 0 : 1,
              }}
            />
          );
        }),
      )}
      {copy.page.lines.map((line, i) => {
        const marked = MARKS.some((m) => m.lines.includes(i));
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: LINE.left,
              top: lineTop(i),
              height: LINE.h,
              lineHeight: `${LINE.h}px`,
              fontFamily: SERIF,
              fontWeight: 400,
              fontSize: LINE.size,
              letterSpacing: -0.5,
              color: C.ink,
              whiteSpace: "nowrap",
              opacity: marked ? (lifted ? 0 : 1) : 0.92 - dim * 0.7,
            }}
          >
            {line}
          </div>
        );
      })}
      <svg width={PAGE.w} height={PAGE.h} style={{ position: "absolute", left: 0, top: 0, opacity: lifted ? 0 : 1 }}>
        {MARKS.filter((m) => m.kind === "underline").map((m, mi) =>
          m.lines.map((li) => {
            const y = lineTop(li) + 86;
            const w = lineWidth(copy.page.lines[li]);
            const d = tween(g, m.at, m.at + 13, 0, 1, Easing.bezier(0.45, 0, 0.2, 1));
            return (
              <path
                key={`${mi}-${li}`}
                d={`M ${LINE.left - 8} ${y} C ${LINE.left + w * 0.3} ${y - 5}, ${LINE.left + w * 0.65} ${y + 6}, ${LINE.left + w + 10} ${y - 3}`}
                fill="none"
                stroke="#2d2d2a"
                strokeOpacity={0.85}
                strokeWidth={5.5}
                strokeLinecap="round"
                pathLength={1}
                strokeDasharray={1}
                strokeDashoffset={1 - d}
              />
            );
          }),
        )}
      </svg>
      <div
        style={{ position: "absolute", bottom: 64, width: "100%", textAlign: "center", fontFamily: SERIF, fontSize: 26, color: "rgba(23,32,27,0.45)" }}
      >
        {copy.page.number}
      </div>
      {MARKS.map((m, i) => (
        <PickBox key={i} m={m} f={sf - SNAP.picked[0] - i * 5} hide={lifted} />
      ))}
    </div>
  );
};

/** A green box with a check that snaps onto a mark the moment the photo is taken. */
const PickBox: React.FC<{ m: Mark; f: number; hide: boolean }> = ({ m, f, hide }) => {
  if (f < 0 || hide) return null;
  const k = tween(f, 0, 9, 0, 1, Easing.out(Easing.back(2.2)));
  const glow = interpolate(f, [0, 4, 18], [0, 1, 0.35], clamp);
  const b = markBox(m);
  return (
    <div
      style={{
        position: "absolute",
        left: b.x,
        top: b.y,
        width: b.w,
        height: b.h,
        borderRadius: 18,
        border: `5px solid ${C.green}`,
        background: "rgba(111,191,149,0.14)",
        boxShadow: `0 0 ${50 * glow}px rgba(111,191,149,0.9)`,
        opacity: Math.min(1, k * 1.5),
        transform: `scale(${1.18 - 0.18 * k})`,
      }}
    >
      <Check size={54} style={{ position: "absolute", left: -27, top: -27, transform: `scale(${k})` }} />
    </div>
  );
};

const Check: React.FC<{ size: number; style?: React.CSSProperties }> = ({ size, style }) => (
  <div
    style={{
      width: size,
      height: size,
      borderRadius: size / 2,
      background: C.green,
      border: "4px solid #fff",
      boxShadow: "0 6px 16px rgba(0,0,0,0.3)",
      display: "flex",
      alignItems: "center",
      justifyContent: "center",
      ...style,
    }}
  >
    <svg width={size * 0.5} height={size * 0.5} viewBox="0 0 24 24">
      <path d="M5 12.5l4.5 4.5L19 7.5" fill="none" stroke="#fff" strokeWidth={3.4} strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  </div>
);

const Viewfinder: React.FC = () => {
  const f = useCurrentFrame() - START.snap;
  if (f < 0 || f > 22) return null;
  const k = tween(f, SNAP.corners[0], SNAP.corners[1], 0, 1, Easing.bezier(0.2, 0.9, 0.1, 1));
  const box = {
    l: interpolate(k, [0, 1], [10, PAGE.left - 26]),
    t: interpolate(k, [0, 1], [360, PAGE.top - 26]),
    r: interpolate(k, [0, 1], [W - 10, PAGE.left + PAGE.w + 26]),
    b: interpolate(k, [0, 1], [H - 60, PAGE.top + PAGE.h + 26]),
  };
  const a = tween(f, 0, 3) * tween(f, 14, 22, 1, 0);
  const L = 76;
  const st = { position: "absolute" as const, width: L, height: L, borderColor: "#fff", borderStyle: "solid" as const };
  return (
    <div style={{ position: "absolute", inset: 0, opacity: a }}>
      <div style={{ ...st, left: box.l, top: box.t, borderWidth: "7px 0 0 7px", borderTopLeftRadius: 24 }} />
      <div style={{ ...st, left: box.r - L, top: box.t, borderWidth: "7px 7px 0 0", borderTopRightRadius: 24 }} />
      <div style={{ ...st, left: box.l, top: box.b - L, borderWidth: "0 0 7px 7px", borderBottomLeftRadius: 24 }} />
      <div style={{ ...st, left: box.r - L, top: box.b - L, borderWidth: "0 7px 7px 0", borderBottomRightRadius: 24 }} />
    </div>
  );
};

/** The click: the frame blinks shut, then a white flash. */
const Shutter: React.FC = () => {
  const f = useCurrentFrame() - START.snap - SNAP.shutter;
  if (f < 0 || f > 14) return null;
  const close = interpolate(f, [0, 2, 5], [0, 1, 0], clamp);
  const flash = interpolate(f, [2, 4, 14], [0, 0.9, 0], clamp);
  return (
    <>
      <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: (H / 2) * close, background: "#000" }} />
      <div style={{ position: "absolute", left: 0, right: 0, bottom: 0, height: (H / 2) * close, background: "#000" }} />
      <AbsoluteFill style={{ background: "#fff", opacity: flash }} />
    </>
  );
};

/** Each picked mark jumps off the page as a card, then the cards drop into the phone. */
const LiftCards: React.FC = () => {
  const g = useCurrentFrame();
  const sf = g - START.snap;
  if (sf < SNAP.lift[0] || g >= START.capture + 16) return null;
  const into = tween(g - START.capture, 0, 14, 0, 1, Easing.in(Easing.cubic));
  const targets = [
    { y: 760, rot: -2.2 },
    { y: 1060, rot: 1.6 },
  ];
  return (
    <>
      {MARKS.map((m, i) => {
        const k = tween(sf, SNAP.lift[0] + i * 4, SNAP.lift[1] + i * 4, 0, 1, Easing.bezier(0.2, 1.25, 0.3, 1));
        const b = markBox(m);
        const cardW = 780;
        const from = { x: PAGE.left + b.x, y: PAGE.top + b.y, w: b.w, h: b.h };
        const toH = m.lines.length > 1 ? 250 : 190;
        const to = { x: (W - cardW) / 2, y: targets[i].y - toH / 2, w: cardW, h: toH };
        const x = interpolate(k, [0, 1], [from.x, to.x]);
        const y = interpolate(k, [0, 1], [from.y, to.y]) + Math.sin((sf - SNAP.lift[1]) / 8 + i) * 4 * tween(sf, SNAP.lift[1], SNAP.lift[1] + 6);
        const w = interpolate(k, [0, 1], [from.w, to.w]);
        const h = interpolate(k, [0, 1], [from.h, to.h]);
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: x,
              top: y,
              width: w,
              height: h,
              transform: `rotate(${targets[i].rot * k}deg) translateY(${into * (900 - i * 200)}px) scale(${1 - into * 0.5})`,
              opacity: 1 - into,
            }}
          >
            <div
              style={{
                position: "absolute",
                inset: 0,
                borderRadius: 30,
                background: "#fff",
                border: `5px solid ${k < 0.5 ? C.green : "transparent"}`,
                boxShadow: `0 ${36 * k}px ${90 * k}px rgba(0,0,0,0.38)`,
              }}
            />
            {m.kind === "highlight" ? (
              <div style={{ position: "absolute", left: 44, top: 34, width: 120 * k, height: 10, borderRadius: 5, background: "#D7F15A" }} />
            ) : (
              <div style={{ position: "absolute", left: 44, top: 38, width: 120 * k, height: 5, borderRadius: 3, background: C.ink, opacity: 0.8 }} />
            )}
            <div
              style={{
                position: "absolute",
                left: 44,
                right: 44,
                top: 0,
                bottom: 0,
                display: "flex",
                alignItems: "center",
                fontFamily: SERIF,
                fontWeight: 600,
                fontSize: interpolate(k, [0, 1], [LINE.size, 44]),
                lineHeight: 1.45,
                letterSpacing: -1,
                color: C.ink,
                paddingTop: 16,
              }}
            >
              <div>
                {m.lines.map((li) => (
                  <div key={li} style={{ whiteSpace: "nowrap" }}>
                    {copy.page.lines[li]}
                  </div>
                ))}
              </div>
            </div>
            <Check size={58} style={{ position: "absolute", right: -18, top: -22, transform: `scale(${tween(sf, SNAP.lift[1] - 6 + i * 4, SNAP.lift[1] + 4 + i * 4, 0, 1, Easing.out(Easing.back(2.4)))})` }} />
          </div>
        );
      })}
    </>
  );
};

// ---------------------------------------------------------------------------------------------------------------
// Phone with app screens. Screenshots: 1206 x 2622 (iPhone 17 simulator).

const SHOT = { w: 1206, h: 2622 };
const BEZEL = 16;
const SCREEN_W = 640;
const S = SCREEN_W / SHOT.w;
const SCREEN_H = Math.round(SHOT.h * S);
const PHONE = { w: SCREEN_W + BEZEL * 2, h: SCREEN_H + BEZEL * 2, left: (W - SCREEN_W - BEZEL * 2) / 2, top: 500 };
const SCREEN = { left: PHONE.left + BEZEL, top: PHONE.top + BEZEL };

type Cam = { k?: number; z: number; fx: number; fy: number; ty: number };
const REST: Cam = { z: 1, fx: SHOT.w / 2, fy: SHOT.h / 2, ty: SCREEN.top + SCREEN_H / 2 };

/** A cut of a screen recording (or a still) placed in a scene. `at` is seconds into the recording. */
type Clip = { src: string; from: number; len: number; at?: number };
/** A tap or swipe drawn over the screen, in recording px, at a scene frame. */
type Touch = { f: number; x: number; y: number; toY?: number };
/** Per scene: what is on screen and where the camera goes (focus in recording px, zoom, canvas y of the focus). */
type PhoneScene = {
  id: SceneId;
  clips: Clip[];
  touches: Touch[];
  focus: Cam;
  zoomIn: [number, number];
  zoomOut: [number, number];
};
// Recordings: xcrun simctl io recordVideo of the Debug app (1206 x 2622), converted to 30 fps. Tap points are the
// simulator taps (721 x 1568 tap space) times 1206/721.
const PHONE_SCENES: PhoneScene[] = [
  {
    id: "capture",
    clips: [
      { src: "rec-finding.mp4", from: 0, len: 12, at: 2.0 },
      { src: "rec-pick.mp4", from: 12, len: 78, at: 7.34 },
    ],
    touches: [{ f: 62, x: 117, y: 1044 }],
    focus: { z: 1.5, fx: 603, fy: 940, ty: 1040 },
    zoomIn: [12, 26],
    zoomOut: [74, 90],
  },
  {
    id: "review",
    clips: [
      { src: "rec-flow.mp4", from: 0, len: 30, at: 10.6 },
      { src: "rec-flow.mp4", from: 30, len: 30, at: 14.6 },
      { src: "rec-flow.mp4", from: 60, len: 30, at: 17.9 },
      { src: "rec-flow.mp4", from: 90, len: 30, at: 21.6 },
    ],
    touches: [
      { f: 21, x: 826, y: 1756 },
      { f: 48, x: 117, y: 1940 },
      { f: 80, x: 1050, y: 2175 },
      { f: 103, x: 602, y: 2420 },
    ],
    focus: { z: 1.36, fx: 603, fy: 1780, ty: 1170 },
    zoomIn: [4, 16],
    zoomOut: [104, 120],
  },
  {
    id: "shorts",
    clips: [
      { src: "rec-shorts.mp4", from: 0, len: 45, at: 13.91 },
      { src: "rec-shorts.mp4", from: 45, len: 50, at: 18.24 },
    ],
    touches: [
      { f: 11, x: 602, y: 1840, toY: 669 },
      { f: 56, x: 1102, y: 1375 },
    ],
    focus: { z: 1.18, fx: 700, fy: 1250, ty: 1150 },
    zoomIn: [40, 56],
    zoomOut: [200, 201],
  },
  {
    id: "wrap",
    clips: [
      { src: "rec-flow.mp4", from: 0, len: 75, at: 30.92 },
      { src: "wrap-end.png", from: 75, len: 30 },
    ],
    touches: [{ f: 6, x: 719, y: 2420 }],
    focus: { z: 1.4, fx: 603, fy: 845, ty: 1040 },
    zoomIn: [44, 64],
    zoomOut: [200, 201],
  },
];

/** A quick punch on every tap: the camera nudges in and settles. */
const punch = (sc: PhoneScene, f: number) =>
  sc.touches.reduce((acc, t) => {
    const d = f - t.f;
    return acc + (d >= 0 && d < 10 ? Math.sin((d / 10) * Math.PI) * 0.03 : 0);
  }, 0);

const camAt = (sc: PhoneScene, f: number): Cam => {
  const k = tween(f, sc.zoomIn[0], sc.zoomIn[1], 0, 1, inOut) * (1 - tween(f, sc.zoomOut[0], sc.zoomOut[1], 0, 1, inOut));
  return {
    k,
    z: REST.z + (sc.focus.z - REST.z) * k,
    fx: REST.fx + (sc.focus.fx - REST.fx) * k,
    fy: REST.fy + (sc.focus.fy - REST.fy) * k,
    ty: REST.ty + (sc.focus.ty - REST.ty) * k,
  };
};

const PhoneLayer: React.FC = () => {
  const g = useCurrentFrame();
  const first = START.capture;
  const last = START.end;
  if (g < first || g >= last + 12) return null;
  const sc = PHONE_SCENES.find((p) => g >= START[p.id] && g < START[p.id] + LEN[p.id]) ?? PHONE_SCENES[PHONE_SCENES.length - 1];
  const f = g - START[sc.id];
  const cam = camAt(sc, f);
  cam.z *= 1 + punch(sc, f);
  const rise = tween(g - first, 0, 16, 0, 1, Easing.bezier(0.16, 1, 0.3, 1));
  const exit = tween(g - last, -14, 10, 0, 1, inOut);
  // focus point on the canvas, at zoom 1
  const px = SCREEN.left + cam.fx * S;
  const py = SCREEN.top + cam.fy * S;
  const tx = W / 2 - px;
  const ty = cam.ty - py;
  // a zoomed screen slides under the captions; fade it out above them
  const mask = "linear-gradient(180deg, transparent 0px, transparent 400px, #000 520px)";
  return (
    <div
      style={{
        position: "absolute",
        inset: 0,
        opacity: rise * (1 - exit),
        transform: `perspective(1600px) translateY(${(1 - rise) * 700 + exit * 80}px) rotateX(${(1 - rise) * 28}deg) scale(${1 - exit * 0.06})`,
        WebkitMaskImage: mask,
        maskImage: mask,
      }}
    >
      <div
        style={{
          position: "absolute",
          inset: 0,
          transformOrigin: `${px}px ${py}px`,
          transform: `translate(${tx * (cam.k ?? 0)}px, ${ty}px) scale(${cam.z})`,
        }}
      >
        <Phone>
          {PHONE_SCENES.map((p) => (
            <Sequence key={p.id} from={START[p.id]} durationInFrames={LEN[p.id] + (p.id === "wrap" ? 30 : WHIP)} layout="none">
              <SceneScreen sc={p} />
            </Sequence>
          ))}
        </Phone>
      </div>
    </div>
  );
};

/** One scene's footage. A new scene whips in from the right over the last one, which slides away to the left. */
const WHIP = 8;
const SceneScreen: React.FC<{ sc: PhoneScene }> = ({ sc }) => {
  const f = useCurrentFrame();
  const first = PHONE_SCENES.indexOf(sc) === 0;
  const k = first ? 1 : tween(f, 0, WHIP, 0, 1, Easing.bezier(0.2, 0.8, 0.2, 1));
  const away = tween(f, LEN[sc.id], LEN[sc.id] + WHIP, 0, 1, Easing.bezier(0.6, 0, 0.8, 0.4));
  const blur = (1 - k) * 14 + away * 10;
  return (
    <div
      style={{
        position: "absolute",
        inset: 0,
        transform: `translateX(${(1 - k) * SCREEN_W - away * SCREEN_W * 0.35}px)`,
        filter: `blur(${blur}px) brightness(${1 - away * 0.35})`,
        boxShadow: first ? undefined : "-30px 0 60px rgba(0,0,0,0.25)",
      }}
    >
      <div style={{ position: "absolute", inset: 0, background: C.paper }} />
      {sc.clips.map((c, i) => (
        <Sequence key={i} from={c.from} durationInFrames={c.len + (i === sc.clips.length - 1 ? 30 : 0)} layout="none">
          {c.src.endsWith(".mp4") ? (
            <OffthreadVideo
              src={staticFile(c.src)}
              trimBefore={Math.round((c.at ?? 0) * 30)}
              muted
              style={{ position: "absolute", left: 0, top: 0, width: SCREEN_W, height: SCREEN_H }}
            />
          ) : (
            <Img src={staticFile(c.src)} style={{ position: "absolute", left: 0, top: 0, width: SCREEN_W, height: SCREEN_H }} />
          )}
        </Sequence>
      ))}
      {sc.touches.map((t, i) => (
        <Touch key={i} f={f} t={t} />
      ))}
    </div>
  );
};

const Phone: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div style={{ position: "absolute", left: PHONE.left, top: PHONE.top, width: PHONE.w, height: PHONE.h }}>
    {[
      { side: "left", top: 220, h: 64 },
      { side: "left", top: 320, h: 116 },
      { side: "left", top: 452, h: 116 },
      { side: "right", top: 350, h: 180 },
    ].map((b, i) => (
      <div
        key={i}
        style={
          {
            position: "absolute",
            top: b.top,
            height: b.h,
            width: 6,
            borderRadius: 3,
            [b.side]: -5,
            background: "linear-gradient(90deg,#3a3f48,#1b1e24)",
          } as React.CSSProperties
        }
      />
    ))}
    <div
      style={{
        position: "absolute",
        inset: 0,
        borderRadius: 100,
        background: "linear-gradient(145deg,#4a505b 0%,#22262d 30%,#14161a 60%,#3a3f48 100%)",
        boxShadow: "0 60px 150px rgba(0,0,0,0.55), inset 0 0 0 1.5px rgba(255,255,255,0.18)",
      }}
    />
    <div style={{ position: "absolute", inset: 5, borderRadius: 95, background: "#050608" }} />
    <div
      style={{
        position: "absolute",
        left: BEZEL,
        top: BEZEL,
        width: SCREEN_W,
        height: SCREEN_H,
        borderRadius: 84,
        overflow: "hidden",
        background: C.paper,
      }}
    >
      {children}
    </div>
  </div>
);

/** A finger: a soft dot that presses (tap) or travels (swipe), with a ring on release. */
const Touch: React.FC<{ f: number; t: Touch }> = ({ f, t }) => {
  const d = f - t.f;
  if (d < -6 || d > 20) return null;
  const swipe = t.toY !== undefined;
  const travel = swipe ? tween(d, 0, 10, 0, 1, inOut) : 0;
  const y = swipe ? t.y + (t.toY! - t.y) * travel : t.y;
  const show = tween(d, -6, 0) * tween(d, swipe ? 10 : 4, swipe ? 16 : 12, 1, 0);
  const press = swipe ? 1 : interpolate(d, [-6, 0, 4], [1.15, 0.85, 1], clamp);
  const ring = tween(d, 0, 16, 0, 1, Easing.out(Easing.cubic));
  return (
    <>
      <div
        style={{
          position: "absolute",
          left: t.x * S - 34,
          top: y * S - 34,
          width: 68,
          height: 68,
          borderRadius: 34,
          background: "rgba(255,255,255,0.55)",
          border: "2px solid rgba(23,32,27,0.25)",
          boxShadow: "0 6px 20px rgba(0,0,0,0.18)",
          opacity: show,
          transform: `scale(${press})`,
        }}
      />
      {!swipe && d >= 0 ? (
        <div
          style={{
            position: "absolute",
            left: t.x * S - 50,
            top: t.y * S - 50,
            width: 100,
            height: 100,
            borderRadius: 50,
            border: `4px solid rgba(47,107,79,0.85)`,
            opacity: 0.9 * (1 - ring),
            transform: `scale(${0.4 + ring * 1.3})`,
          }}
        />
      ) : null}
    </>
  );
};

// ---------------------------------------------------------------------------------------------------------------
// End card

/** The app icon (AppIcon.icon layers), built up: grey lines, the quotes, then the green line drawn like the pencil mark. */
const IconMark: React.FC<{ f: number }> = ({ f }) => {
  const line1 = tween(f, 8, 24, 0, 1, inOut);
  const line3 = tween(f, 12, 28, 0, 1, inOut);
  const quotes = tween(f, 14, 30, 0, 1, Easing.out(Easing.back(1.6)));
  const mark = tween(f, 26, 44, 0, 1, Easing.bezier(0.45, 0, 0.25, 1));
  return (
    <svg width={300} height={300} viewBox="0 0 1024 1024">
      <defs>
        <filter id="iconShadow" x="-20%" y="-20%" width="140%" height="140%">
          <feDropShadow dx="0" dy="6" stdDeviation="10" floodColor="#000" floodOpacity="0.15" />
        </filter>
      </defs>
      <rect width="1024" height="1024" fill="#fff" />
      <rect x="184" y="516" width={Math.max(60, 656 * line1)} height="60" rx="30" fill="#A3ACA7" opacity={line1 > 0 ? 1 : 0} />
      <rect x="184" y="778" width={Math.max(60, 466 * line3)} height="60" rx="30" fill="#A3ACA7" opacity={line3 > 0 ? 1 : 0} />
      <g filter="url(#iconShadow)">
        <g opacity={Math.min(1, quotes * 1.4)} transform={`translate(362.7 320.9) scale(${0.852 * quotes} ${-0.852 * quotes}) translate(-227.5 -670.5)`}>
          <path
            d="M118 528C153 528 180 554 180 589C180 614 172 634 143 653L95 686C114 731 149 762 203 787L192 813C102 779 43 711 43 626C43 600 49 573 63 551C77 539 95 528 118 528ZM326 528C362 528 389 554 389 589C389 614 380 634 352 653L304 686C323 731 358 762 412 787L401 813C310 779 252 711 252 626C252 600 258 573 271 551C285 539 303 528 326 528Z"
            fill={C.green}
            stroke={C.green}
            strokeWidth={34}
            strokeLinejoin="round"
          />
        </g>
        <rect x="184" y="639" width={Math.max(76, 656 * mark)} height="76" rx="38" fill={C.green} opacity={mark > 0 ? 1 : 0} />
      </g>
    </svg>
  );
};

const End: React.FC = () => {
  const f = useCurrentFrame() - START.end;
  if (f < 0) return null;
  const k = tween(f, 4, 30);
  const t = tween(f, 14, 36);
  const e = copy.scenes.end;
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
      <div
        style={{
          width: 300,
          height: 300,
          borderRadius: 68,
          overflow: "hidden",
          transform: `translateY(${(1 - k) * 40 - 120}px) scale(${0.88 + 0.12 * k})`,
          opacity: k,
          boxShadow: "0 40px 100px rgba(0,0,0,0.45)",
        }}
      >
        <IconMark f={f} />
      </div>
      <div
        style={{
          position: "absolute",
          top: H / 2 + 110,
          width: "100%",
          textAlign: "center",
          opacity: t,
          transform: `translateY(${(1 - t) * 20}px)`,
        }}
      >
        <div style={{ fontFamily: SERIF, fontWeight: 900, fontSize: 84, color: "#fff", letterSpacing: -2 }}>
          {e.name}
          <span style={{ color: "#6FBF95" }}>.</span>
        </div>
        <div style={{ marginTop: 18, fontFamily: SANS, fontWeight: 500, fontSize: 32, color: "rgba(255,255,255,0.74)" }}>{e.sub}</div>
      </div>
    </AbsoluteFill>
  );
};

// ---------------------------------------------------------------------------------------------------------------

export const Preview: React.FC = () => (
  <AbsoluteFill style={{ overflow: "hidden" }}>
    <Background />
    <Page />
    <Viewfinder />
    <PhoneLayer />
    <LiftCards />
    <Shutter />
    {ORDER.filter((id): id is Exclude<SceneId, "end"> => id !== "end").map((id) => (
      <Caption key={id} id={id} />
    ))}
    <End />
  </AbsoluteFill>
);
