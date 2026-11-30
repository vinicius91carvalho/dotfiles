#!/usr/bin/env bash
set -euo pipefail

RESET="\033[0m"
BOLD="\033[1m"
DIM="\033[2m"

C_CYAN="\033[36m"
C_GREEN="\033[32m"
C_YELLOW="\033[33m"
C_RED="\033[31m"
C_MAGENTA="\033[35m"
C_WHITE="\033[37m"

SEP="${DIM}│${RESET}"

color_pct() {
  local val
  val=$(printf "%.0f" "$1" 2>/dev/null) || val=0
  if [ "$val" -ge 90 ]; then
    printf "${C_RED}${BOLD}%s%%${RESET}" "$val"
  elif [ "$val" -ge 70 ]; then
    printf "${C_YELLOW}%s%%${RESET}" "$val"
  else
    printf "${C_GREEN}%s%%${RESET}" "$val"
  fi
}

pct_color() {
  local val
  val=$(printf "%.0f" "$1" 2>/dev/null) || val=0
  if [ "$val" -ge 90 ]; then printf "%b" "$C_RED"
  elif [ "$val" -ge 70 ]; then printf "%b" "$C_YELLOW"
  else printf "%b" "$C_GREEN"; fi
}

make_bar() {
  local width=10 val filled empty bar="" i
  val=$(printf "%.0f" "$1" 2>/dev/null) || val=0
  [ "$val" -lt 0 ] && val=0
  [ "$val" -gt 100 ] && val=100
  filled=$(( (val * width + 50) / 100 ))
  empty=$(( width - filled ))
  for ((i = 0; i < filled; i++)); do bar="${bar}█"; done
  for ((i = 0; i < empty; i++)); do bar="${bar}░"; done
  printf "%s" "$bar"
}

fmt_dur() {
  local s="$1" d h m sec
  [ "$s" -le 0 ] && { printf "now"; return; }
  d=$(( s / 86400 ))
  h=$(( (s % 86400) / 3600 ))
  m=$(( (s % 3600) / 60 ))
  sec=$(( s % 60 ))
  if [ "$d" -gt 0 ]; then printf "%dd %dh" "$d" "$h"
  elif [ "$h" -gt 0 ]; then printf "%dh %dm" "$h" "$m"
  elif [ "$m" -gt 0 ]; then printf "%dm %ds" "$m" "$sec"
  else printf "%ds" "$sec"; fi
}

fmt_tokens() {
  local n="$1"
  if [ -z "$n" ] || [ "$n" = "null" ]; then echo "0"; return; fi
  if [ "$n" -ge 1000000 ]; then
    awk -v n="$n" 'BEGIN { printf "%.1fM", n / 1000000 }'
  elif [ "$n" -ge 1000 ]; then
    printf "%dk" "$(( n / 1000 ))"
  else
    echo "$n"
  fi
}

dir_has_entries() {
  [ -d "$1" ] || return 1
  local entry
  for entry in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    [ -e "$entry" ] && return 0
  done
  return 1
}

join_parts() {
  local out="" p
  for p in "$@"; do
    [ -z "$p" ] && continue
    if [ -z "$out" ]; then out="$p"; else out="${out}  ${SEP}  ${p}"; fi
  done
  printf "%s" "$out"
}

input=$(cat)

fields=$(printf '%s' "$input" | jq -r '[
  (.model.display_name // "-"),
  (.model.effort // "-"),
  (.workspace.current_dir // .cwd // "-"),
  (if (.context_window.used_percentage | type) == "number" then .context_window.used_percentage else "-" end),
  (.context_window.total_input_tokens // 0),
  (.context_window.total_output_tokens // 0),
  (.context_window.context_window_size // 0),
  (if (.cost.total_usd | type) == "number" then .cost.total_usd else "-" end),
  (if (.cost.estimated // false) then "1" else "0" end),
  (.cycle_mode // "-")
] | @tsv')

IFS=$'\t' read -r model effort cwd used_pct total_in total_out ctx_size cost cost_est cycle_mode <<EOF
$fields
EOF

[ "$model" = "-" ] && model=""
[ "$effort" = "-" ] && effort=""
[ "$cwd" = "-" ] && cwd=""
[ "$used_pct" = "-" ] && used_pct=""
[ "$cost" = "-" ] && cost=""
[ "$cycle_mode" = "-" ] && cycle_mode=""

model_part=""
if [ -n "$model" ]; then
  model_part="${BOLD}${C_CYAN}[${model}"
  if [ -n "$effort" ]; then
    model_lower=$(printf '%s' "$model" | tr '[:upper:]' '[:lower:]')
    effort_lower=$(printf '%s' "$effort" | tr '[:upper:]' '[:lower:]')
    case "$model_lower" in
      *"($effort_lower)"*) ;;
      *) model_part="${model_part}${RESET}${DIM} · ${RESET}${BOLD}${C_MAGENTA}${effort}${RESET}${BOLD}${C_CYAN}" ;;
    esac
  fi
  model_part="${model_part}]${RESET}"
fi

mode_part=""
[ -n "$cycle_mode" ] && mode_part="${C_YELLOW}${cycle_mode}${RESET}"

dir_part=""
[ -n "$cwd" ] && dir_part="📁 ${C_WHITE}$(basename "$cwd")${RESET}"

git_part=""
if [ -n "$cwd" ]; then
  git_meta=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref HEAD --show-toplevel 2>/dev/null || true)
  branch=${git_meta%%$'\n'*}
  top=${git_meta#*$'\n'}
  if [ -n "$branch" ] && [ -n "$top" ] && [ "$top" != "$git_meta" ]; then
    cur_wt=$(basename "$top")
    git_part="🌿 ${C_WHITE}${branch}${RESET} ${DIM}@${cur_wt}${RESET}"

    common_raw=$(git -C "$cwd" --no-optional-locks rev-parse --git-common-dir 2>/dev/null || true)
    common_git=""
    case "$common_raw" in
      /*) common_git=$common_raw ;;
      ?*) common_git=$(CDPATH= cd -- "$cwd/$common_raw" 2>/dev/null && pwd -P) || common_git="" ;;
    esac
    if [ -n "$common_git" ] && dir_has_entries "$common_git/worktrees"; then
      all_wt=$(git -C "$cwd" --no-optional-locks worktree list --porcelain 2>/dev/null \
        | awk -v cur="$cur_wt" '
            /^worktree / { name=$2; sub(".*/","",name) }
            /^branch /   { br=$2; sub("refs/heads/","",br);
                           token=(name==cur?"*":"") br; out=out (out?" ":"") token; count++ }
            /^detached/  { token=(name==cur?"*":"") "(detached)"; out=out (out?" ":"") token; count++ }
            END { if (count > 1) print out }')
      if [ -n "$all_wt" ]; then
        git_part="${git_part} ${DIM}worktrees(${all_wt})${RESET}"
      fi
    fi
  fi
fi

ctx_part=""
if [[ "$used_pct" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
  in_fmt=$(fmt_tokens "$total_in")
  out_fmt=$(fmt_tokens "$total_out")
  size_fmt=$(fmt_tokens "$ctx_size")
  ctx_part="$(pct_color "$used_pct")$(make_bar "$used_pct")${RESET} $(color_pct "$used_pct") ${DIM}(${in_fmt}in ${out_fmt}out / ${size_fmt})${RESET}"
fi

cost_part=""
if [[ "$cost" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
  cost_fmt=$(printf "%.2f" "$cost" 2>/dev/null) || cost_fmt="$cost"
  cost_prefix=""
  [ "$cost_est" = "1" ] && cost_prefix="~"
  cost_part="${C_GREEN}${cost_prefix}\$${cost_fmt}${RESET}"
fi

quota_part=""
while IFS=$'\t' read -r q_key q_used q_reset; do
  [ -z "$q_key" ] && continue
  seg="${C_MAGENTA}${q_key}${RESET}"
  if [ "$q_used" != "-" ]; then
    seg="${seg} $(color_pct "$q_used")"
  fi
  if [ "$q_reset" != "-" ] && [[ "$q_reset" =~ ^[0-9]+$ ]]; then
    seg="${seg} ${DIM}(⏱ $(fmt_dur "$q_reset"))${RESET}"
  fi
  if [ -z "$quota_part" ]; then quota_part="$seg"; else quota_part="${quota_part}  ${seg}"; fi
done < <(printf '%s' "$input" | jq -r '
  (.quota // {})
  | to_entries
  | sort_by(.key)
  | .[]
  | select((.value.disabled // false) | not)
  | [
      .key,
      (if (.value.remaining_fraction | type) == "number" then ((1 - .value.remaining_fraction) * 100) else "-" end),
      (if (.value.reset_in_seconds | type) == "number" then (.value.reset_in_seconds | floor) else "-" end)
    ]
  | @tsv
')

tmux_part=""
if [ -n "${TMUX:-}" ] && command -v tmux >/dev/null 2>&1; then
  tmux_session=$(tmux display-message -p '#S' 2>/dev/null || true)
  [ -n "$tmux_session" ] && tmux_part="${C_YELLOW}tmux${RESET}${DIM}:${RESET}${C_YELLOW}${tmux_session}${RESET}"
fi

id_part="$model_part"
[ -n "$mode_part" ] && id_part="${id_part:+$id_part }$mode_part"
[ -n "$dir_part" ] && id_part="${id_part:+$id_part }$dir_part"

line1=$(join_parts "$id_part" "$git_part")
line2=$(join_parts "$ctx_part" "$cost_part" "$quota_part" "$tmux_part")

if [ -n "$line1" ] && [ -n "$line2" ]; then
  printf "%b\n%b\n" "$line1" "$line2"
else
  printf "%b\n" "${line1}${line2}"
fi
