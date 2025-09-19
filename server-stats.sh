#!/usr/bin/env bash
# Server Performance Stats — portable Bash script
# Works on most Linux distros without extra packages

set -euo pipefail

NO_COLOR=0
[[ "${1:-}" == "--no-color" ]] && NO_COLOR=1

# ---------- helpers ----------
cecho() {
  local color="$1"; shift
  if [[ $NO_COLOR -eq 1 ]]; then
    echo -e "$*"
  else
    # basic colors
    case "$color" in
      h) printf "\e[1;36m%s\e[0m\n" "$*";;  # header cyan bold
      k) printf "\e[1;35m%s\e[0m\n" "$*";;  # key magenta bold
      g) printf "\e[1;32m%s\e[0m\n" "$*";;  # green bold
      y) printf "\e[1;33m%s\e[0m\n" "$*";;  # yellow bold
      r) printf "\e[1;31m%s\e[0m\n" "$*";;  # red bold
      *) echo -e "$*";;
    esac
  fi
}

have_cmd(){ command -v "$1" >/dev/null 2>&1; }

hr(){ printf '%*s\n' "$(tput cols 2>/dev/null || echo 80)" '' | tr ' ' '─'; }

# ---------- OS / meta ----------
print_meta(){
  cecho h "• System Info"
  local os=""
  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    os="${PRETTY_NAME:-$NAME}"
  fi
  [[ -z "$os" ]] && os=$(uname -srvm 2>/dev/null || echo "Unknown")
  echo "OS:        ${os}"
  echo "Kernel:    $(uname -r 2>/dev/null || echo '?')"
  echo "Hostname:  $(hostname 2>/dev/null || echo '?')"
  echo "Uptime:    $(uptime -p 2>/dev/null || cut -d' ' -f1- -s </proc/uptime)"
  echo "Load Avg:  $(cut -d' ' -f1-3 /proc/loadavg)"
  echo "Users:     $(who | awk '{print $1}' | sort -u | paste -sd, - || echo '-')"
  if have_cmd lastb && [[ -r /var/log/btmp ]]; then
    echo "Failed logins (recent): $(lastb -n 50 2>/dev/null | grep -E '^[a-zA-Z0-9]' | wc -l)"
  fi
  hr
}

# ---------- CPU ----------
cpu_usage(){
  # read /proc/stat twice to compute active % (independent of locale/tools)
  read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 g1 gn1 < /proc/stat
  local t1=$((u1+n1+s1+i1+w1+q1+sq1+st1))
  local idle1=$((i1+w1))
  sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 g2 gn2 < /proc/stat
  local t2=$((u2+n2+s2+i2+w2+q2+sq2+st2))
  local idle2=$((i2+w2))
  local dt=$((t2 - t1))
  local didle=$((idle2 - idle1))
  if [[ $dt -gt 0 ]]; then
    awk -v dt="$dt" -v didle="$didle" 'BEGIN{printf "%.2f", (1 - didle/dt)*100}'
  else
    echo "0.00"
  fi
}

# ---------- Memory ----------
mem_stats(){
  # Use MemAvailable for realistic "free"
  awk '
    /^MemTotal:/      {tot=$2}
    /^MemAvailable:/  {ava=$2}
    END{
      used=tot-ava
      p= (tot>0)? (used*100/tot): 0
      printf "Total: %.2f GiB | Used: %.2f GiB | Free: %.2f GiB | Used: %.2f%%\n", tot/1048576, used/1048576, ava/1048576, p
    }' /proc/meminfo
}

# ---------- Disk ----------
disk_stats(){
  # Sum all block devices except tmpfs/devtmpfs/squashfs
  df -B1 -x tmpfs -x devtmpfs -x squashfs 2>/dev/null \
    | awk 'NR>1 {size+=$2; used+=$3; avail+=$4} END{
        pct=(size>0)? used*100/size : 0
        printf "Total: %.2f GiB | Used: %.2f GiB | Free: %.2f GiB | Used: %.2f%%\n", size/1073741824, used/1073741824, avail/1073741824, pct
      }'
}

# ---------- Top processes ----------
top5_cpu(){
  if have_cmd ps; then
    ps -eo pid,comm,%cpu,%mem --sort=-%cpu | awk 'NR==1 || NR<=6 {print}'
  else
    echo "ps command not found."
  fi
}

top5_mem(){
  if have_cmd ps; then
    ps -eo pid,comm,%cpu,%mem --sort=-%mem | awk 'NR==1 || NR<=6 {print}'
  else
    echo "ps command not found."
  fi
}

# ---------- Output ----------
main(){
  cecho k "SERVER PERFORMANCE STATS"
  date
  hr

  print_meta

  cecho h "• CPU Usage (total)"
  printf "Used: %s%%\n" "$(cpu_usage)"
  hr

  cecho h "• Memory Usage"
  mem_stats
  hr

  cecho h "• Disk Usage"
  disk_stats
  hr

  cecho h "• Top 5 Processes by CPU"
  top5_cpu
  hr

  cecho h "• Top 5 Processes by Memory"
  top5_mem
  hr
}

main
