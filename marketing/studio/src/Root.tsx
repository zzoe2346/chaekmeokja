import { Composition } from "remotion";
import { Preview, TOTAL } from "./Preview";

// App Store app preview: 886 x 1920 portrait, 30 fps, 15-30 s.
export const Root = () => (
  <Composition id="Preview" component={Preview} durationInFrames={TOTAL} fps={30} width={886} height={1920} />
);
