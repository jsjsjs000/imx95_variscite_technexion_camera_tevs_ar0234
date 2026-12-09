git clone https://github.com/jsjsjs000/imx95_variscite_technexion_camera_tevs_ar0234.git
cd ~/imx95_variscite_technexion_camera_tevs_ar0234/

source /opt/fsl-imx-xwayland/6.18-wrynose/environment-setup-armv8-2a-poky-linux
export LDFLAGS=  # for Kernel modules, not userspace
export LOCALVERSION=  # fix vermagic

make

scp build/tevs.ko root@192.168.3.11:/lib/modules/6.18.20-var-lts-next-gd5ff2e1753d1/kernel/drivers/media/i2c/

# i.MX:
depmod
modprobe tevs

# Device Tree
# copy to Kernel
cp device-tree/imx95-var-dart-sonata-pco.dts ~/imx95-var-dart-linux/arch/arm64/boot/dts/freescale/

code ~/imx95-var-dart-linux/arch/arm64/boot/dts/freescale/imx95-var-dart-sonata-pco.dts

code ~/imx95-var-dart-linux/arch/arm64/boot/dts/freescale/Makefile
# ---------------------------------------
dtb-$(CONFIG_ARCH_MXC) += imx95-var-dart-sonata-pco.dtb
# ---------------------------------------

make -j$(nproc) dtbs

scp ~/imx95-var-dart-linux/arch/arm64/boot/dts/freescale/imx95-var-dart-sonata-pco.dtb root@192.168.3.11:/boot/

# U-boot:
setenv fdt_file imx95-var-dart-sonata-pco.dtb                                              
saveenv                                                                                    
reset

# test
i2cdetect -y 2
#> 0x48 as UU

i2ctransfer -y 2 w2@0x48 0x30 0x00 r2
#> 0x1a 0x06

i2ctransfer -y 2 w2@0x48 0x30 0x02 r2
#> 0x00 0x01

# debug
ls /dev/video*
#> video0   video10  video12  video3   video5   video7   video9
#> video1   video11  video2   video4   video6   video8

ls /dev/media*
#> media0

lsmod | grep tevs
#> tevs                   36864  1

dmesg | grep 'csi\|tevs'
#> tevs: loading out-of-tree module taints kernel.
#> tevs 2-0048: tevs_probe() device node: camera@48
#> tevs 2-0048: Version:26.6.0.1
#> tevs 2-0048: Product:TEVS-AR0234, HeaderVer:3, MIPI_Rate:800
#> tevs 2-0048: Chip ID: 0x0A56
#> tevs 2-0048: probe success

v4l2-ctl --list-devices
v4l2-ctl -d /dev/video0 --list-formats-ext
media-ctl -d /dev/media0 -p

ls -l /dev/media*
ls -l /dev/v4l-subdev*
ls -l /dev/video*
ls -l /sys/class/media/
dmesg | grep -Ei 'isi|csi|tevs|ov5640|formatter|media|v4l2|async'
cat /sys/kernel/debug/devices_deferred
mount -t debugfs debugfs /sys/kernel/debug
cat /sys/kernel/debug/devices_deferred
zcat /proc/config.gz | grep -E \
    'CONFIG_MEDIA_CONTROLLER|CONFIG_VIDEO_V4L2_SUBDEV_API|CONFIG_VIDEO_IMX|CONFIG_VIDEO_MXC'

grep -nE 'ov5640_mipi1|mipi_csi1|formatter@120' arch/arm64/boot/dts/freescale/imx95*


  # Upload and install autostart Media Control service
scp scripts/camera0-init.sh root@192.168.3.11:/usr/bin/
scp scripts/camera0-init.service root@192.168.3.11:/etc/systemd/system/

# i.MX:
chmod +x /usr/bin/camera0-init.sh

systemctl daemon-reload
systemctl enable camera0-init.service
systemctl start camera0-init.service

# get status
systemctl status camera0-init.service

# get log
journalctl -u camera0-init.service -b

# In next dependence service (with GStreamer), add:
# Requires=camera0-init.service
# After=camera0-init.service


# test receive frames
v4l2-ctl -d /dev/video0 \
    --set-fmt-video=width=1280,height=720,pixelformat=YUYV \
    --stream-mmap=4 \
    --stream-count=100 \
    --stream-to=/dev/null

# GStreamer waylandsink
gst-launch-1.0 -v \
    v4l2src device=/dev/video0 ! \
    video/x-raw,format=YUY2,width=1280,height=720 ! \
    fpsdisplaysink video-sink=waylandsink sync=false

# UDP server - 20 Mb/s, VBR, maksymalny QP (Quantization Parameter) ustawiony na 25
gst-launch-1.0 -v \
    v4l2src device=/dev/video0 ! \
    video/x-raw,format=NV12,width=1280,height=720 ! \
    v4l2h264enc extra-controls="controls,\
        frame_level_rate_control_enable=1,\
        h264_mb_level_rate_control=1,\
        video_bitrate_mode=0,\
        video_bitrate=20000000,\
        h264_minimum_qp_value=8,\
        h264_maximum_qp_value=25,\
        video_gop_size=30" ! \
    h264parse ! \
    rtph264pay config-interval=1 pt=96 mtu=1400 ! \
    udpsink host=192.168.3.10 port=8888 sync=false

# UDP server - Tryb stałego QP – wysoka jakość niezależnie od bitrate
gst-launch-1.0 -v \
    v4l2src device=/dev/video0 ! \
    video/x-raw,format=NV12,width=1280,height=720 ! \
    v4l2h264enc extra-controls="controls,\
        frame_level_rate_control_enable=0,\
        h264_mb_level_rate_control=0,\
        h264_i_frame_qp_value=18,\
        h264_p_frame_qp_value=18,\
        h264_b_frame_qp_value=18,\
        video_gop_size=30" ! \
    h264parse ! \
    rtph264pay config-interval=1 pt=96 mtu=1400 ! \
    udpsink host=192.168.3.10 port=8888 sync=false

# PC Ubuntu UDP client
gst-launch-1.0 -v \
    udpsrc port=8888 caps="application/x-rtp,media=video,encoding-name=H264,payload=96,clock-rate=90000" ! \
    rtph264depay ! \
    h264parse ! \
    avdec_h264 ! \
    videoconvert ! \
    fpsdisplaysink video-sink=autovideosink sync=false


# Create manual /dev/media0 pipeline
media-ctl -d /dev/media0 -R "'crossbar' [
    2/0 -> 5/0 [1],
    2/0 -> 6/0 [0],
    2/0 -> 7/0 [0],
    2/0 -> 8/0 [0],
    2/0 -> 9/0 [0],
    2/0 -> 10/0 [0],
    2/0 -> 11/0 [0],
    2/0 -> 12/0 [0]
]"

media-ctl -d /dev/media0 -l "'tevs 2-0048':0 -> 'csidev-4ad30000.csi':0 [1]"
media-ctl -d /dev/media0 -l "'csidev-4ad30000.csi':1 -> '4ac10000.syscon:formatter@20':0 [1]"
media-ctl -V "'tevs 2-0048':0 [fmt:UYVY8_1X16/1280x720@1/60 field:none]"
media-ctl -V "'csidev-4ad30000.csi':0 [fmt:UYVY8_1X16/1280x720 field:none]"
media-ctl -V "'4ac10000.syscon:formatter@20':0 [fmt:UYVY8_1X16/1280x720 field:none]"
media-ctl -V "'crossbar':2 [fmt:UYVY8_1X16/1280x720 field:none]"
media-ctl -V "'mxc_isi.0':0 [fmt:UYVY8_1X16/1280x720 field:none]"

# debug
media-ctl --get-v4l2 "'tevs 2-0048':0"
#> [stream:0 fmt:UYVY8_1X16/1280x720@1/60 field:none colorspace:srgb xfer:srgb ycbcr:601 quantization:full-range
#> crop.bounds:(0,0)/1920x1200
#> crop:(0,0)/1280x720]

# set exposure
CAM=$(media-ctl -d /dev/media0 -e "tevs 2-0048")
echo $CAM
#> /dev/v4l-subdev11

v4l2-ctl -d "$CAM" --list-ctrls-menus
v4l2-ctl -d "$CAM" --get-ctrl=exposure,exposure_mode

# 60 FPS - works ok
v4l2-ctl -d "$CAM" --set-ctrl=max_fps=60
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_upper=15000
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_max=15000
v4l2-ctl -d "$CAM" --set-ctrl=exposure_mode=1

# 90 FPS - works - more noise ?
v4l2-ctl -d "$CAM" --set-ctrl=max_fps=90
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_upper=10000
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_max=10000
v4l2-ctl -d "$CAM" --set-ctrl=exposure_mode=1

# 100 FPS - not works on 2 lanes CSI-2

# 120 FPS - not works on 2 lanes CSI-2
v4l2-ctl -d "$CAM" --set-ctrl=max_fps=120
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_upper=7000
v4l2-ctl -d "$CAM" --set-ctrl=ae_exposure_max=7000
v4l2-ctl -d "$CAM" --set-ctrl=exposure_mode=1
