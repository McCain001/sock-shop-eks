#!/usr/bin/env bash
# quick look at a box: `sudo sysinfo`
set -uo pipefail

echo "host:     $(hostname)"
echo "uptime:  $(uptime -p)"
echo "load:     $(cut -d' ' -f1-3 /proc/loadavg)"
echo "memory:   $(free -h | awk '/^Mem:/ {print $3 " used / " $2}')"
echo "disk /:   $(df -h / | awk 'NR==2 {print $3 " used / " $2 " (" $5 ")"}')"
echo "nginx:    $(systemctl is-active nginx)"
echo "fail2ban: $(systemctl is-active fail2ban)"
echo "ufw:      $(ufw status | head -1 | cut -d' ' -f2)"
if [[ -f /var/run/reboot-required ]]; then
  echo "** reboot required **"
fi
