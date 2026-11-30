#!/usr/bin/env bash
# Drill 11: the site loses power. The device's RTC battery is flat, so it boots believing it's 1 January 2024.
mkdir -p /var/lib/device
echo "2024-01-01 00:00:00" > /var/lib/device/rtc-reset
echo "Power outage at the Japan site. Devices are back up... but uploads are failing. Over to you."
