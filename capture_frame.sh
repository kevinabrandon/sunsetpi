#!/bin/bash

#
# capture_frame.sh - takes one frame from the camera into RAWFILE. The camera
# is SUNSETPI_CAMERA in config.sh:
#
#   raspistill  the Raspberry Pi camera (the default): raspistill on the older
#               Raspberry Pi OS, rpicam-still (or libcamera-still) on the newer
#   reolink     a Reolink IP camera's snapshot API, at SUNSETPI_CAMERA_HOST
#               with SUNSETPI_CAMERA_USER / SUNSETPI_CAMERA_PASSWORD
#   snapshot    any camera that serves a JPEG at a URL, SUNSETPI_CAMERA_URL,
#               with the same user and password for HTTP basic or digest
#               authentication when they are set
#   rtsp        any camera with an RTSP stream, SUNSETPI_CAMERA_URL: one frame
#               is grabbed with ffmpeg
#
# For the IP cameras the file is kept only if it really is a JPEG (a camera
# answers an error with HTML or JSON), and a missing or placeholder password
# is refused before the camera is called, since cron would otherwise try four
# times a minute and some cameras lock the account after a few bad logins.
#
# USAGE: capture_frame.sh RAWFILE
#

rawFile=$1
camera=${SUNSETPI_CAMERA:-raspistill}
# the setting this project had before SUNSETPI_CAMERA: a host means Reolink
if [ "$camera" = "raspistill" ] && [ -n "$SUNSETPI_CAMERA_HOST" ]; then
  camera=reolink
fi

needs_password() {
  case "$SUNSETPI_CAMERA_PASSWORD" in
    ""|put-the-camera-password-here)
      echo "capture_frame.sh: SUNSETPI_CAMERA_PASSWORD is not set in config.local.sh; not calling the camera" >&2
      exit 1 ;;
  esac
}

is_jpeg() {
  [ "$(head -c 2 "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = "ffd8" ]
}

case "$camera" in
  raspistill)
    # I've found that you need to give it over 2 seconds for it to get the
    # automatic exposure settings right. So here we use 3 seconds.
    still=raspistill
    command -v raspistill >/dev/null || still=rpicam-still
    command -v rpicam-still >/dev/null || [ "$still" = raspistill ] || still=libcamera-still
    $still -t 3000 -o "$rawFile" -q 94
    ;;
  reolink)
    needs_password
    curl -s -m 20 -G "http://$SUNSETPI_CAMERA_HOST/cgi-bin/api.cgi?cmd=Snap&channel=0&rs=sunsetpi$(date +%s)" \
      --data-urlencode "user=$SUNSETPI_CAMERA_USER" \
      --data-urlencode "password=$SUNSETPI_CAMERA_PASSWORD" \
      -o "$rawFile"
    ;;
  snapshot)
    if [ -n "$SUNSETPI_CAMERA_USER" ]; then
      needs_password
      curl -s -m 20 --anyauth -u "$SUNSETPI_CAMERA_USER:$SUNSETPI_CAMERA_PASSWORD" "$SUNSETPI_CAMERA_URL" -o "$rawFile"
    else
      curl -s -m 20 "$SUNSETPI_CAMERA_URL" -o "$rawFile"
    fi
    ;;
  rtsp)
    # give up after 20 s like the curl paths, so a stalled stream cannot pile up
    # one ffmpeg per cron run all day
    timeout 25 ffmpeg -nostdin -loglevel error -y -rtsp_transport tcp -rw_timeout 20000000 \
      -i "$SUNSETPI_CAMERA_URL" -frames:v 1 -q:v 2 -f image2 "$rawFile"
    ;;
  *)
    echo "capture_frame.sh: unknown SUNSETPI_CAMERA '$camera'" >&2
    exit 1 ;;
esac

if [ "$camera" != "raspistill" ] && ! is_jpeg "$rawFile"; then
  echo "capture_frame.sh: no JPEG from the $camera camera: $(head -c 200 "$rawFile" 2>/dev/null | tr -d '\n')" >&2
  rm -f "$rawFile"
  exit 1
fi
