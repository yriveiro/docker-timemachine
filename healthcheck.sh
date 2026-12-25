#!/bin/sh

set -eu

exit_code=0

for process in dbus-daemon avahi-daemon smbd nmbd
do
  if pgrep "${process}" >/dev/null 2>&1
  then
    echo "${process} is running"
  else
    echo "${process} is NOT running"
    exit_code=1
  fi
done

exit "${exit_code}"
