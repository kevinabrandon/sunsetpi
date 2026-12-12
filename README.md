# sunsetpi - A Raspberry Pi powered, automated time-lapse project

Photos are taken regularly throughout the day.  At the end of the day a 4k time-lapse is generated and uploaded to YouTube.

Currently running at [Nipomo Sunset Pi](https://www.youtube.com/channel/UCCDV0KIy-Mpz2MSu-qr2w9A) on YouTube.

## Features
- A daily 4K time-lapse from an hour before sunrise to an hour after sunset, made right after the last photo
  and uploaded to YouTube.
- Slows down for the hour around sunset.
- A title screen with the date, the weather and the music credit, and royalty-free music.
- Weather captions every 10 minutes (time, temperature, wind, rain so far) from an Ambient Weather station.
- A monthly recap, three seconds from each day.
- Long-term time-lapses, one frame a day at solar noon or at sunset, across years.
- Works with the Raspberry Pi camera or any IP camera (Reolink, snapshot URL or RTSP stream).
- Sunrise and sunset tables generated for your location.
- Archives each day to a NAS and prunes the frames, locally and (optionally) in the archive.

## Planned
- [ ] Make the YouTube thumbnail be about 15 minutes before sunset.
- [ ] Automatically maintain monthly playlists on YouTube (August 2020, September 2020, etc.).
- [ ] Make the latest video always the featured video on the channel.
- [ ] Links to previous years' videos.

## Dependencies
* [imagemagick](https://imagemagick.org/) - for resizing and cropping
* [ffmpeg](https://ffmpeg.org/) - for encoding video
* [Google API Python Client](https://github.com/googleapis/google-api-python-client) - for uploading to YouTube

## Recommended Hardware
* [Raspberry Pi 4 4-8GB](https://www.raspberrypi.org/products/raspberry-pi-4-model-b/) (tested with a pi 3 b+ but was unable to encode higher than 1080p)
* [Raspberry Pi HQ Camera](https://www.raspberrypi.org/products/raspberry-pi-high-quality-camera/)
* [Raspberry Pi HQ Camera Lens - Wide Angle](https://www.canakit.com/raspberry-pi-hq-camera-6mm-wide-angle-lens.html)
* [Raspberry Pi PoE HAT](https://www.raspberrypi.org/products/poe-hat/)
* [Outdoor CCTV Camera Housing](https://www.amazon.com/gp/product/B015HSSMSQ/)
* USB External Drive - it generates more than 5 GB of images a day and about 2 TB a year (assuming you want to save the raw images).

## Setup

**[SETUP.md](SETUP.md)** takes you from a bare Linux box or Raspberry Pi and a camera (the Pi camera, a
Reolink, any snapshot URL or any RTSP stream) to a daily video on YouTube: the packages, the camera, the
solar tables for your location, the cron lines, the first video, the archive and pruning, the weather
captions and the YouTube project and authorization. Defaults, including the name on the title card and the YouTube
title, description and tag templates, are in `config.sh`; everything your machine does differently, and every
password or key, goes in `config.local.sh`, which git ignores.

## Day to day

- Logs are in `logs/`: `trigger_cam.err` for the capture, `make_daily_timelapse.log` and
  `make_monthly_timelapse.log` for the videos and uploads, `prune_youtube.log` for the channel cleanup.
- A day the box was off at sunset: `make_daily_timelapse.sh YYYY-MM-DD`. A month's recap:
  `make_monthly_recap_timelapse.sh YYYY MM 80`. A long-term time-lapse: `make_yearly_timelapse.sh noon 0m`
  (the published two-year videos were `noon 0m` and `sunset -5m`); upload it by hand and add its captions
  with `upload_captions.py`.
- Before each new year: `make_solar_tables.py LAT LON YEAR`. Without the year's tables the capture refuses to run.
- `archive_to_nas.sh --all` catches the archive up after an outage; `prune_frames.py --dry-run --tier 1 DAY`
  shows what a prune would delete. The frames kept for the long-term time-lapses are the ones nearest the
  offsets in `SUNSETPI_KEEP_NOON` and `SUNSETPI_KEEP_SUNSET` in `config.sh` (solar noon, and sunset with
  5, 10, 15, 20 and 30 minutes either side); a long-term time-lapse at another offset needs unpruned days.
- `prune_youtube.py` lists the title-only daily videos on the channel (the title card alone, from nights
  without frames) and deletes them with `--delete`, within the API quota (about 190 a day).
- `youtube_auth.py` prints the token's state; `--authorize` gets a new one. Google revokes a token unused for
  six months, so if uploads are off for long, run it now and then.
