#!/bin/sh
set -e

MEDIA=/dev/media0
WIDTH=1280
HEIGHT=720
FPS=60
FORMAT=UYVY8_1X16

# Wait for camera registration
for i in $(seq 1 50); do
    if media-ctl -d "$MEDIA" -e "tevs 2-0048" >/dev/null 2>&1; then
        break
    fi
    sleep 0.2
done

# Configure crossbar routing
media-ctl -d "$MEDIA" -R "'crossbar' [
    2/0 -> 5/0 [1],
    2/0 -> 6/0 [0],
    2/0 -> 7/0 [0],
    2/0 -> 8/0 [0],
    2/0 -> 9/0 [0],
    2/0 -> 10/0 [0],
    2/0 -> 11/0 [0],
    2/0 -> 12/0 [0]
]"

# Enable links
media-ctl -d "$MEDIA" -l "'tevs 2-0048':0 -> 'csidev-4ad30000.csi':0 [1]"

media-ctl -d "$MEDIA" -l "'csidev-4ad30000.csi':1 -> '4ac10000.syscon:formatter@20':0 [1]"

FMT="${FORMAT}/${WIDTH}x${HEIGHT}"
media-ctl -d "$MEDIA" -V "'tevs 2-0048':0 [fmt:${FMT}@1/${FPS} field:none]"
media-ctl -d "$MEDIA" -V "'csidev-4ad30000.csi':0 [fmt:${FMT} field:none]"
media-ctl -d "$MEDIA" -V "'4ac10000.syscon:formatter@20':0 [fmt:${FMT} field:none]"
media-ctl -d "$MEDIA" -V "'crossbar':2 [fmt:${FMT} field:none]"
media-ctl -d "$MEDIA" -V "'mxc_isi.0':0 [fmt:${FMT} field:none]"

# Configure automatic exposure
CAM=$(media-ctl -d "$MEDIA" -e "tevs 2-0048")
EXPOSURE_MAX=$((900000 / FPS))

v4l2-ctl -d "$CAM" --set-ctrl=max_fps=$FPS
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_upper=$EXPOSURE_MAX
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_max=$EXPOSURE_MAX
v4l2-ctl -d "$CAM" --set-ctrl=exposure_mode=1

echo "TEVS camera initialized: ${WIDTH}x${HEIGHT} @ ${FPS} FPS"
