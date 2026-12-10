#!/usr/bin/python3

# make_solar_tables.py - writes the yearly sunrise, sunset and solar noon
# tables that solar_times.py reads, in the same layout as the tables the NOAA
# Solar Calculator (https://gml.noaa.gov/grad/solcalc/) produces: one row per
# day of the month, one column per month, local clock time (daylight saving
# applied per date). Sunrise and sunset to the minute, solar noon to the
# second. It uses NOAA's own algorithm (the spreadsheet / solcalc.js
# equations), so the files match what the website gives for the same spot to
# within the rounding.
#
# USAGE: make_solar_tables.py LAT LON YEAR [--tz ZONE] [--out DIR]
#   LAT, LON  decimal degrees, west and south negative (37.8199 -122.4783)
#   YEAR      the year to write
#   --tz      IANA zone name, default: the box's own time zone
#   --out     where to write, default $SUNSETPI_PATH/solar-tables
#
# Writes YEAR-sunrise.csv, YEAR-sunset.csv and YEAR-solarnoon.csv.
# Needs python 3.9+ (zoneinfo).

import argparse
import calendar
import math
import os
import sys
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
          "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


def julian_day(d):
    """Julian day at 0h UT of a calendar date (NOAA getJD)."""
    y, m = d.year, d.month
    if m <= 2:
        y -= 1
        m += 12
    a = y // 100
    b = 2 - a + a // 4
    return (math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1))
            + d.day + b - 1524.5)


def julian_cent(jd):
    return (jd - 2451545.0) / 36525.0


def geom_mean_long_sun(t):
    return (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360.0


def geom_mean_anomaly_sun(t):
    return 357.52911 + t * (35999.05029 - 0.0001537 * t)


def eccentricity(t):
    return 0.016708634 - t * (0.000042037 + 0.0000001267 * t)


def sun_eq_of_center(t):
    m = math.radians(geom_mean_anomaly_sun(t))
    return (math.sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + math.sin(2 * m) * (0.019993 - 0.000101 * t)
            + math.sin(3 * m) * 0.000289)


def sun_apparent_long(t):
    true_long = geom_mean_long_sun(t) + sun_eq_of_center(t)
    omega = 125.04 - 1934.136 * t
    return true_long - 0.00569 - 0.00478 * math.sin(math.radians(omega))


def obliquity_correction(t):
    seconds = 21.448 - t * (46.8150 + t * (0.00059 - t * 0.001813))
    e0 = 23.0 + (26.0 + seconds / 60.0) / 60.0
    omega = 125.04 - 1934.136 * t
    return e0 + 0.00256 * math.cos(math.radians(omega))


def sun_declination(t):
    sint = (math.sin(math.radians(obliquity_correction(t)))
            * math.sin(math.radians(sun_apparent_long(t))))
    return math.degrees(math.asin(sint))


def equation_of_time(t):
    """Minutes the sundial is ahead of the clock."""
    eps = math.radians(obliquity_correction(t))
    l0 = math.radians(geom_mean_long_sun(t))
    e = eccentricity(t)
    m = math.radians(geom_mean_anomaly_sun(t))
    y = math.tan(eps / 2.0) ** 2
    etime = (y * math.sin(2 * l0) - 2 * e * math.sin(m)
             + 4 * e * y * math.sin(m) * math.cos(2 * l0)
             - 0.5 * y * y * math.sin(4 * l0)
             - 1.25 * e * e * math.sin(2 * m))
    return math.degrees(etime) * 4.0


def hour_angle_sunrise(lat, dec):
    lat_r, dec_r = math.radians(lat), math.radians(dec)
    arg = (math.cos(math.radians(90.833)) / (math.cos(lat_r) * math.cos(dec_r))
           - math.tan(lat_r) * math.tan(dec_r))
    if arg < -1.0 or arg > 1.0:
        return None  # polar day or night
    return math.acos(arg)


def sunrise_set_utc(rise, jd, lat, lon):
    t = julian_cent(jd)
    eq = equation_of_time(t)
    dec = sun_declination(t)
    ha = hour_angle_sunrise(lat, dec)
    if ha is None:
        return None
    if not rise:
        ha = -ha
    delta = lon + math.degrees(ha)
    return 720.0 - 4.0 * delta - eq  # minutes after 0h UT


def sunrise_set_minutes_utc(rise, d, lat, lon):
    jd = julian_day(d)
    first = sunrise_set_utc(rise, jd, lat, lon)
    if first is None:
        return None
    return sunrise_set_utc(rise, jd + first / 1440.0, lat, lon)


def solar_noon_minutes_utc(d, lon):
    jd = julian_day(d)
    tnoon = julian_cent(jd - lon / 360.0)
    offset = 720.0 - lon * 4.0 - equation_of_time(tnoon)
    newt = julian_cent(jd + offset / 1440.0)
    return 720.0 - lon * 4.0 - equation_of_time(newt)


def utc_offset_minutes(d, zone):
    """The zone's UTC offset (daylight saving included) on that date."""
    local_noon = datetime(d.year, d.month, d.day, 12, tzinfo=zone)
    return local_noon.utcoffset().total_seconds() / 60.0


def fmt(minutes, with_seconds):
    """NOAA's timeString: floor to seconds, then round the shown unit."""
    minutes %= 1440.0
    hour = math.floor(minutes / 60.0)
    fmin = 60.0 * (minutes / 60.0 - hour)
    minute = math.floor(fmin)
    second = math.floor(60.0 * (fmin - minute) + 0.5)
    if second > 59:
        second = 0
        minute += 1
    if not with_seconds and second >= 30:
        minute += 1
    if minute > 59:
        minute = 0
        hour += 1
    hour %= 24
    if with_seconds:
        return "%d:%02d:%02d" % (hour, minute, second)
    return "%d:%02d" % (hour, minute)


def table(year, lat, lon, zone, which):
    rows = []
    for day in range(1, 32):
        cells = [str(day)]
        for month in range(1, 13):
            if day > calendar.monthrange(year, month)[1]:
                cells.append("")
                continue
            d = date(year, month, day)
            off = utc_offset_minutes(d, zone)
            if which == "solarnoon":
                cells.append(fmt(solar_noon_minutes_utc(d, lon) + off, True))
            else:
                m = sunrise_set_minutes_utc(which == "sunrise", d, lat, lon)
                cells.append("" if m is None else fmt(m + off, False))
        rows.append(",".join(cells))
    return "Day," + ",".join(MONTHS) + "\n" + "\n".join(rows) + "\n"


def local_zone():
    """the box's time zone: /etc/timezone, the /etc/localtime link, or TZ"""
    name = os.getenv("TZ")
    if not name and os.path.isfile("/etc/timezone"):
        with open("/etc/timezone") as f:
            name = f.read().strip()
    if not name and os.path.islink("/etc/localtime"):
        target = os.path.realpath("/etc/localtime")
        if "/zoneinfo/" in target:
            name = target.split("/zoneinfo/", 1)[1]
    if not name:
        sys.exit("make_solar_tables.py: cannot tell the box's time zone; pass --tz ZONE")
    print("time zone: %s" % name, file=sys.stderr)
    return ZoneInfo(name)


def main():
    p = argparse.ArgumentParser(description="write the yearly NOAA-style solar tables")
    p.add_argument("lat", type=float, help="latitude, south negative")
    p.add_argument("lon", type=float, help="longitude, west negative")
    p.add_argument("year", type=int)
    p.add_argument("--tz", default=None, help="IANA time zone (default: the box's own)")
    p.add_argument("--out", default=None,
                   help="output directory (default $SUNSETPI_PATH/solar-tables)")
    args = p.parse_args()

    out = args.out
    if out is None:
        out = os.path.join(os.getenv("SUNSETPI_PATH", os.path.dirname(os.path.abspath(__file__))),
                           "solar-tables")
    os.makedirs(out, exist_ok=True)
    zone = ZoneInfo(args.tz) if args.tz else local_zone()
    for which in ("sunrise", "sunset", "solarnoon"):
        path = os.path.join(out, "%d-%s.csv" % (args.year, which))
        with open(path, "w") as f:
            f.write(table(args.year, args.lat, args.lon, zone, which))
        print(path)


if __name__ == "__main__":
    main()
