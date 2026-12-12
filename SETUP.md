# Setting up sunsetpi from scratch

This takes you from a Linux box and a camera to a daily time-lapse on YouTube. Each step ends with a way to
check it worked. Budget an hour, most of it waiting for a video to encode.

## 1. What you need

- **A Linux box that stays on.** A Raspberry Pi 4 or 5, a small PC, a NAS that runs Debian, a VM: anything
  with Debian, Ubuntu or Raspberry Pi OS and a few hundred GB of disk (a day of frames is 0.5 to 5 GB
  depending on the camera; see step 8 for keeping that in check). Commands below assume you are logged in
  to it over ssh.
- **A camera.** One of:
  - a Raspberry Pi camera module on the Pi itself (the original setup: an HQ camera on a Pi 4), or
  - an IP camera on your network that either serves a JPEG snapshot over HTTP or has an RTSP stream. Nearly
    every security camera does both: Reolink, Amcrest, Dahua, Hikvision, Axis, Ubiquiti, Wyze with the RTSP
    firmware, and so on. You need its address on your network and its login.
- **Optional:** an Ambient Weather station for weather captions (step 9), a Google account with a YouTube
  channel for the uploads (step 10), a NAS share for an archive (step 8).

The box needs the camera's view of the sky, not the camera's cloud account: the frames are taken on your
network, the cloud is never involved.

## 2. Install the tools

```sh
sudo apt update
sudo apt install -y git ffmpeg imagemagick curl python3 bc
```

On a Raspberry Pi with a camera module, see the Pi camera part of step 4 for the camera tools.

## 3. Get the project

```sh
cd ~
git clone https://github.com/kevinabrandon/sunsetpi.git
cd sunsetpi
cp config.local.sh.example config.local.sh
```

Everything you change goes in `config.local.sh`. It is ignored by git, so a `git pull` later never
touches your settings or your passwords. `config.sh` holds the defaults and the comments explaining each one.

Put your name on it: `SUNSETPI_TITLE` in `config.local.sh` is the name on every title card (and on YouTube,
`SUNSETPI_PROJECT_URL`, the tags and the title and description templates in `config.sh` can be overridden
there too; `{date}`, `{month}`, `{music}` and the other words in braces are filled in at upload time).

Make the folder the frames and videos live in, and give it a title picture (any JPEG for now; replace it
with a nice frame from your camera later, it is the background of every video's title card):

```sh
mkdir -p ~/sunsetpi-data
cp some-picture.jpg ~/sunsetpi-data/title-image.jpg
```

## 4. Point it at your camera

Edit `config.local.sh`. Pick one of the four camera kinds.

**A Reolink camera** (the snapshot API; this is what the Nipomo channel uses):

```sh
export SUNSETPI_CAMERA=reolink
export SUNSETPI_CAMERA_HOST=192.168.1.50
export SUNSETPI_CAMERA_USER=admin
export SUNSETPI_CAMERA_PASSWORD=the-password-from-the-reolink-app
```

**Any camera with a snapshot URL.** Find the URL that returns a JPEG; the common ones:

| Camera | Snapshot URL |
|---|---|
| Amcrest, Dahua | `http://CAM/cgi-bin/snapshot.cgi?channel=1` |
| Hikvision, Annke, many rebrands | `http://CAM/ISAPI/Streaming/channels/101/picture` |
| Axis | `http://CAM/axis-cgi/jpg/image.cgi` |
| Ubiquiti UniFi Protect (with "anonymous snapshot" on) | `http://CAM/snap.jpeg` |
| Foscam | `http://CAM/cgi-bin/CGIProxy.fcgi?cmd=snapPicture2&usr=USER&pwd=PASS` |

```sh
export SUNSETPI_CAMERA=snapshot
export SUNSETPI_CAMERA_URL="http://192.168.1.50/cgi-bin/snapshot.cgi?channel=1"
export SUNSETPI_CAMERA_USER=admin
export SUNSETPI_CAMERA_PASSWORD=the-password
```

The user and password are sent as HTTP basic or digest authentication, whichever the camera asks for. If
the camera takes them in the URL instead (Foscam), put them there and leave `SUNSETPI_CAMERA_USER` empty.

**Any camera with an RTSP stream.** One frame is grabbed from the stream with ffmpeg, which takes a second
or two. The stream URL is in the camera's manual or app; the common ones:

| Camera | RTSP URL |
|---|---|
| Reolink | `rtsp://USER:PASS@CAM:554/h264Preview_01_main` |
| Amcrest, Dahua | `rtsp://USER:PASS@CAM:554/cam/realmonitor?channel=1&subtype=0` |
| Hikvision | `rtsp://USER:PASS@CAM:554/Streaming/Channels/101` |
| Wyze (RTSP firmware) | `rtsp://USER:PASS@CAM/live` |

```sh
export SUNSETPI_CAMERA=rtsp
export SUNSETPI_CAMERA_URL="rtsp://admin:the-password@192.168.1.50:554/cam/realmonitor?channel=1&subtype=0"
```

**The Raspberry Pi camera.** Plug the ribbon into the Pi's camera connector (the one next to the HDMI
ports, contacts facing the HDMI side), then:

- On Raspberry Pi OS Buster or Bullseye: `sudo raspi-config`, Interface Options, Camera (Bullseye calls it
  Legacy Camera), enable, reboot. `raspistill -o /tmp/t.jpg` should make a picture.
- On Bookworm or newer the camera stack is libcamera: `sudo apt install -y rpicam-apps` (older Bookworm:
  `libcamera-apps`), no enabling needed. `rpicam-still -o /tmp/t.jpg` should make a picture.
  `capture_frame.sh` uses whichever of `raspistill`, `rpicam-still` or `libcamera-still` the Pi has.

```sh
export SUNSETPI_CAMERA=raspistill
```

The capture waits three seconds for the auto exposure to settle, so the Pi camera takes a frame every
minute comfortably but not four a minute: that is fine, the sunset-hour extras simply overlap and some are
skipped. Pick the video size by the camera module: the HQ camera (4056x3040) and Camera Module 3
(4608x2592) crop to 3840x2160; the older v2 module (3280x2464) is better at 2560x1440. A Pi 4 with 4 GB
or more encodes 4K; a Pi 3 manages 1080p (`1920x1080`) and sometimes runs out of memory at 1440p.

If the camera stops answering (`raspistill` hangs, or says it got no data from the sensor) the ribbon or
its connectors are the usual cause; reseat both ends before suspecting anything else.

Then set the video size to the camera's frame size. A 2K camera gives 2560x1440, a 4K one 3840x2160, the Pi
HQ camera 4056x3040 (which is center-cropped to 3840x2160). A frame of any other size is scaled to fill the
video and cropped:

```sh
export SUNSETPI_VIDEO_SIZE=2560x1440
```

**Check it**, whichever camera:

```sh
cd ~/sunsetpi && . ./config.sh
./capture_frame.sh /tmp/test.jpg && identify /tmp/test.jpg
```

You should see `/tmp/test.jpg JPEG 2560x1440 ...`. If instead it says "no JPEG from the camera" it shows
the first part of what the camera sent, usually a login error or an HTML page: fix the URL or the password.
`capture_frame.sh` refuses to run while the password is still the placeholder, because cron would otherwise
hammer the camera and some cameras lock the account after a few bad logins.

**Camera settings worth changing**, in the camera's app:

- Turn off the on-screen name and timestamp (OSD), or they are burned into every frame.
- For a natural fade to black after sunset, set the day/night mode to colour only and turn the infrared
  lights off. Otherwise the picture snaps to black-and-white infrared at dusk, mid-video.
- Set the main stream to the highest resolution the camera has.

## 5. Tell it where you are

The time-lapse runs from an hour before sunrise to an hour after sunset, from yearly tables of sunrise,
solar noon and sunset for your spot. Make them for this year and next with your latitude and longitude
(decimal degrees, west and south negative; your phone's compass app or Google Maps shows them):

```sh
./make_solar_tables.py 37.8199 -122.4783 2026
./make_solar_tables.py 37.8199 -122.4783 2027
```

They land in `solar-tables/`, in the box's own time zone (it prints which; pass `--tz America/New_York` or
the like if the box is on UTC, or set the box's zone with `sudo timedatectl set-timezone America/New_York`
first, which the capture's clock needs anyway). Make a new table each December, or whenever
`trigger_cam.sh` starts complaining in `logs/trigger_cam.err` that the year's table is missing.

**Check it:** `./solar_times.py` prints today's sunrise, solar noon and sunset in local time.

## 6. Start taking pictures

The capture runs from cron, four times a minute (the extra three only fire in the hour around sunset).
Add these lines with `crontab -e`, with your own home directory:

```
SUNSETPI_PATH=/home/you/sunsetpi
* * * * * . $SUNSETPI_PATH/config.sh ; $SUNSETPI_PATH/trigger_cam.sh > /dev/null 2>> $SUNSETPI_PATH/logs/trigger_cam.err
* * * * * . $SUNSETPI_PATH/config.sh ; $SUNSETPI_PATH/trigger_cam.sh 15 > /dev/null 2>> $SUNSETPI_PATH/logs/trigger_cam.err
* * * * * . $SUNSETPI_PATH/config.sh ; $SUNSETPI_PATH/trigger_cam.sh 30 > /dev/null 2>> $SUNSETPI_PATH/logs/trigger_cam.err
* * * * * . $SUNSETPI_PATH/config.sh ; $SUNSETPI_PATH/trigger_cam.sh 45 > /dev/null 2>> $SUNSETPI_PATH/logs/trigger_cam.err
```

and `mkdir -p ~/sunsetpi/logs`. That is the whole schedule: the same script makes the day's video on its
first run after the window closes, an hour after sunset, and the previous month's recap on the first
evening of a month.

**Check it:** during the day, `ls ~/sunsetpi-data/timelapse-raw/$(date +%F)` fills with one frame a minute.
`logs/trigger_cam.err` should stay empty; at night it only says the window is closed.

## 7. The first video

About an hour after sunset the video appears as `~/sunsetpi-data/timelapse-mp4s/YYYY-MM-DD.mp4`, with the
encode's output in `logs/make_daily_timelapse.log`. A day is about a minute of video at 25 fps. To see one
sooner, make a partial day by hand:

```sh
cd ~/sunsetpi && . ./config.sh
./make_daily_timelapse.sh
```

(With `SUNSETPI_UPLOAD` still 0 in `config.local.sh` nothing is uploaded.) The music is picked by the day
of the month from `daily-music/`; the title card from `title-image.jpg`. Copy the mp4 to your computer and
watch it. Once you are happy, replace `title-image.jpg` with a frame you like from `timelapse-raw/`.

## 8. Keeping the disk in check (optional)

Two settings in `config.local.sh`:

- `SUNSETPI_ARCHIVE_PATH=/mnt/nas-sunsetpi`: a mounted network share. After each day's video, its frames
  and the mp4 are copied there (`archive_to_nas.sh`).
- `SUNSETPI_PRUNE=1`: after the video is archived, delete the frames the day no longer needs, keeping the
  80 the monthly recap uses and 12 for the multi-year time-lapses: solar noon, and sunset with 5, 10, 15,
  20 and 30 minutes either side (`prune_frames.py`; the offsets are `SUNSETPI_KEEP_NOON` and
  `SUNSETPI_KEEP_SUNSET`). After the month's recap only the 12 stay. Nothing is deleted unless the
  archive has a copy. Without an archive,
  leave this at 0 and clear old days from `timelapse-raw/` by hand when the disk fills.
- `SUNSETPI_PRUNE_ARCHIVE=1`: prune the archive's copy of each day as well, to the same 80 + 12 frames,
  right after the local prune. A full day of frames is about 500 MB at 1440p and about 45 MB after this,
  which is what makes the archive small enough to back up offsite. The archive is never taken below the
  80 + 12, so every month's recap can still be rebuilt from it.

## 9. Weather captions (optional)

If you have an Ambient Weather station, log in at ambientweather.net, open your account page and create an
Application Key and an API Key, then:

```sh
export SUNSETPI_WEATHER=ambient
export SUNSETPI_AMBIENT_APP_KEY=...
export SUNSETPI_AMBIENT_API_KEY=...
```

Each video then gets a caption track (which the viewer turns on with the CC button on YouTube) with the
time, temperature, wind and the rain so far every 10 minutes, and a line on the title card with the day's
high, low and rain. **Check it:** `./weather.py summary $(date +%F)` prints today's high and low.

## 10. Uploading to YouTube (optional)

This needs a Google Cloud project of your own, once:

1. At https://console.cloud.google.com make a project (call it anything), then under **APIs & Services**
   enable **YouTube Data API v3**.
2. **OAuth consent screen**: External, fill in the app name and your email, add the scopes
   `youtube.upload` and `youtube.force-ssl`, then **Publish** it (so the token lasts; in "Testing" it dies
   after a week). Google shows an "unverified app" warning when you authorize; that is fine for your own use.
3. **Credentials**, create an **OAuth client ID** of type **Desktop app**, download the JSON and save it as
   `~/sunsetpi/client_secrets.json`.
4. Install the client library in a virtualenv the scripts expect at `~/youtube`:

   ```sh
   python3 -m venv ~/youtube
   ~/youtube/bin/pip install google-api-python-client google-auth-oauthlib google-auth-httplib2
   ```

5. Authorize, once, as the Google account that owns the YouTube channel. The box has no browser, so forward
   a port from your computer first:

   ```sh
   ssh -L 8080:localhost:8080 your-box          # from your computer; then, on the box:
   cd ~/sunsetpi && ~/youtube/bin/python youtube_auth.py --authorize --port 8080
   ```

   Open the URL it prints in your computer's browser, pick the channel's account, allow both permissions.
   The token is saved as `youtube-token.json` and refreshed automatically from then on.

6. `export SUNSETPI_UPLOAD=1` in `config.local.sh`. Each day's video is uploaded right after it is made,
   and the monthly recap on the first evening of the month, with the weather captions when there are any.
   The title, description and tags are in `upload_daily_timelapse.sh`; change the wording there.

**Check it:** `~/youtube/bin/python youtube_auth.py` prints the token's scopes and whether captions are
possible. Then run `./make_daily_timelapse.sh` by hand and look for the video on the channel.

Google uploads videos from a new, unreviewed API project as **private**. Everything else works, but to
have them public you fill in YouTube's API compliance form (search "YouTube API Services compliance
audit"), describing the project in a few sentences; approval takes a week or two. The upload quota is
10,000 units a day; a daily video with captions is about 2,050.

## 11. Living with it

- `git pull` in `~/sunsetpi` to update; your `config.local.sh`, tables, token and secrets are untouched.
- Logs are in `~/sunsetpi/logs/`. A day the box was off at sunset can be made later with
  `./make_daily_timelapse.sh YYYY-MM-DD`, a month's recap with `./make_monthly_recap_timelapse.sh YYYY MM 80`.
- Going back to the Pi camera, or to another camera, is only the `SUNSETPI_CAMERA` lines in
  `config.local.sh`; nothing downstream knows which camera the frames came from.
- If the camera ever stops and the uploads keep going, the channel fills with six-second title-only videos.
  `~/youtube/bin/python prune_youtube.py` lists them and `--delete` removes them.
