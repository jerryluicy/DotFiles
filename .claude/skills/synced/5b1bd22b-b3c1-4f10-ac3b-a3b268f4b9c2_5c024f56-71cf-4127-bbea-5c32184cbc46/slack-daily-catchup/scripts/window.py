#!/usr/bin/env python3
"""Print the catch-up window for slack-daily-catchup as JSON.

Window start: 17:00 local time on the previous business day.
  - Yesterday Mon-Fri  -> yesterday 17:00
  - Yesterday Sat/Sun  -> the Friday before, 17:00
Window end: now.

Usage:
  window.py [--tz ZONE] [--now ISO_DATETIME]

  --tz   IANA time zone (default America/Toronto)
  --now  pretend "now" is this time, for tests or past windows
         (e.g. 2026-11-23T09:00; no offset means local to --tz)

Output keys:
  start_local, end_local    ISO times in --tz
  oldest_ts, latest_ts      Unix seconds, for Slack `oldest` / `latest`
  search_after_date         date for a Slack `after:` filter; `after:` is
                            exclusive and day-granular, so this is the day
                            before the start, and results still need
                            filtering by oldest_ts

Exit codes:
  0  success
  2  bad arguments (unknown time zone, unparseable --now)
"""
import argparse
import json
import sys
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError


def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    sys.exit(2)


def compute(now):
    yesterday = (now - timedelta(days=1)).date()
    # weekday(): Mon=0 .. Fri=4, Sat=5, Sun=6
    if yesterday.weekday() >= 5:
        start_day = yesterday - timedelta(days=yesterday.weekday() - 4)
    else:
        start_day = yesterday
    start = datetime(start_day.year, start_day.month, start_day.day, 17, 0, tzinfo=now.tzinfo)
    return {
        "start_local": start.isoformat(),
        "end_local": now.isoformat(),
        "oldest_ts": f"{start.timestamp():.6f}",
        "latest_ts": f"{now.timestamp():.6f}",
        "search_after_date": (start_day - timedelta(days=1)).isoformat(),
    }


def main(argv=None):
    p = argparse.ArgumentParser(description="Catch-up window for slack-daily-catchup.")
    p.add_argument("--tz", default="America/Toronto")
    p.add_argument("--now")
    a = p.parse_args(argv)

    try:
        tz = ZoneInfo(a.tz)
    except (ZoneInfoNotFoundError, ValueError):
        fail(f"unknown time zone '{a.tz}'; pass an IANA name such as America/Toronto")

    if a.now:
        try:
            now = datetime.fromisoformat(a.now)
        except ValueError:
            fail(f"cannot parse --now '{a.now}'; use ISO format such as 2026-11-23T09:00")
        now = now.replace(tzinfo=tz) if now.tzinfo is None else now.astimezone(tz)
    else:
        now = datetime.now(tz)

    print(json.dumps(compute(now), indent=2))


if __name__ == "__main__":
    main()
