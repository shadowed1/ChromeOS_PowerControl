#!/bin/bash
# deep_suspend_battery.sh
# based on /usr/bin/suspend_stress_test
. "/usr/share/misc/shflags"
LOG_FILE="/var/log/sleepcontrol.log"
RED=$'\033[31m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
BLUE=$'\033[34m'
MAGENTA=$'\033[35m'
CYAN=$'\033[36m'
BOLD=$'\033[1m'
RESET=$'\033[0m'

MAX_SLEEP_SECONDS=$((72 * 3600))
WAKE_INTERVAL=43200

set_sleep_mode() {
  if [ ! -e /sys/power/mem_sleep ]; then
    echo "/sys/power/mem_sleep not found."
    return 1
  fi

  if grep -q '\[deep\]' /sys/power/mem_sleep || grep -q 'deep' /sys/power/mem_sleep; then
    echo deep | sudo tee /sys/power/mem_sleep > /dev/null
    if grep -q '\[deep\]' /sys/power/mem_sleep || grep -q 'deep' /sys/power/mem_sleep; then
      return 0
    fi
  fi

  if grep -q '\[s2idle\]' /sys/power/mem_sleep || grep -q 's2idle' /sys/power/mem_sleep; then
    echo s2idle | sudo tee /sys/power/mem_sleep > /dev/null
    return 0
  fi

  return 1
}

set_sleep_mode

session_start="$(cat /sys/class/rtc/rtc0/since_epoch 2>/dev/null)"
[[ -n "$session_start" ]] || session_start="$(printf '%(%s)T' -1)"

total_sleep=0

while true; do
  sync

  echo 0 | sudo tee /sys/class/rtc/rtc0/wakealarm > /dev/null 2>&1
  echo "+${WAKE_INTERVAL}" | sudo tee /sys/class/rtc/rtc0/wakealarm > /dev/null 2>&1

  sudo stop tlsdated >/dev/null 2>&1
  cras_test_client --suspend 30 >/dev/null 2>&1
  sleep 0.1

  start_time="$(cat /sys/class/rtc/rtc0/since_epoch 2>/dev/null)"
  echo mem | sudo tee /sys/power/state >/dev/null 2>&1
  end_time="$(cat /sys/class/rtc/rtc0/since_epoch 2>/dev/null)"

  sudo start tlsdated >/dev/null 2>&1
  cras_test_client --suspend 0 >/dev/null 2>&1

  if [[ -n "$start_time" && -n "$end_time" ]]; then
    actual_sleep_time=$(( end_time - start_time ))
    total_sleep=$(( total_sleep + actual_sleep_time ))
    echo "${BLUE}$(printf '%(%Y-%m-%d %H:%M:%S)T\n' -1) - Battery suspend: slept ${actual_sleep_time}s, total ${total_sleep}s / ${MAX_SLEEP_SECONDS}s${RESET}" >> "$LOG_FILE"
  else
    echo "${YELLOW}$(printf '%(%Y-%m-%d %H:%M:%S)T\n' -1) - Could not read RTC time${RESET}" >> "$LOG_FILE"
  fi

  if [ "$total_sleep" -ge "$MAX_SLEEP_SECONDS" ]; then
    echo "${RED}$(printf '%(%Y-%m-%d %H:%M:%S)T\n' -1) - Battery sleep loop reached ${MAX_SLEEP_SECONDS}s (72 hours), initiating shutdown${RESET}" >> "$LOG_FILE"
    sync
    sudo shutdown -h now >> "$LOG_FILE" 2>&1
    exit 0
  fi

  sleep 15
done
