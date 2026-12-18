#!/bin/sh
# App Store spec: H.264 High, 30 fps, yuv420p, with a silent stereo AAC track (ASC can reject a file with no audio).
set -e
ffmpeg -loglevel error -y -i out/preview-raw.mp4 -f lavfi -i anullsrc=r=48000:cl=stereo \
  -map 0:v -map 1:a -c:v libx264 -profile:v high -level 4.0 -pix_fmt yuv420p -r 30 \
  -b:v 11M -maxrate 12M -bufsize 24M -c:a aac -b:a 256k -shortest -movflags +faststart out/preview.mp4
rm out/preview-raw.mp4
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,channels -show_entries format=duration -of compact out/preview.mp4
