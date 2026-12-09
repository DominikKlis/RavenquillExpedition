#!/usr/bin/env bash
set -u
LUA="${1:-lua}"
cd "$(dirname "$0")/.."
status=0
total_pass=0; total_fail=0; total_skip=0; skipnames=""
summary_body=""
[ -n "${GITHUB_STEP_SUMMARY:-}" ] && summary_body="$(mktemp)"
failed_parts=()
failed_harness_rows=""
blob_base="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}/blob/${GITHUB_SHA:-HEAD}"
md() { if [ -n "$summary_body" ]; then printf '%s\n' "$@" >> "$summary_body"; fi; }
md_cell() { printf '%s' "$1" | sed -e 's/|/\\|/g'; }
printf '%-55s %6s %6s %6s\n' "harness" "passed" "failed" "skipped"
for h in */dev/harness*.lua templates/*/dev/harness*.lua; do
  skip=""
  for s in ${RQ_SKIP:-}; do [ "${h%%/*}" = "$s" ] && skip=1; done
  if [ -n "$skip" ]; then printf '%-55s skipped (RQ_SKIP)\n' "$h"; continue; fi
  out="$("$LUA" "$h" 2>&1)"; code=$?
  counts="$(printf '%s\n' "$out" | grep -oE '[0-9]+ passed, [0-9]+ failed(, [0-9]+ skipped)?' | tail -n 1)"
  p="$(printf '%s' "$counts" | sed -nE 's/^([0-9]+) passed.*/\1/p')"; p="${p:-0}"
  f="$(printf '%s' "$counts" | sed -nE 's/.* ([0-9]+) failed.*/\1/p')"; f="${f:-0}"
  k="$(printf '%s' "$counts" | sed -nE 's/.* ([0-9]+) skipped/\1/p')"; k="${k:-0}"
  printf '%-55s %6s %6s %6s%s\n' "$h" "$p" "$f" "$k" "$([ "$code" -ne 0 ] && echo "  (exit $code)")"
  [ -n "${RQ_VERBOSE:-}" ] && printf '%s\n' "$out"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    printf '    %s\n' "$line"
    name="$(printf '%s\n' "$line" | awk '{ sub(/^SKIP /, ""); i = index($0, ": "); print (i > 0 ? substr($0, 1, i - 1) : $0) }' | tr ' ' '-')"
    skipnames="${skipnames:+$skipnames,}$name"
  done <<< "$(printf '%s\n' "$out" | grep -E '^SKIP ')"
  if [ "$code" -ne 0 ] || [ -z "$counts" ] || [ "$f" -ne 0 ]; then
    printf '%s\n' "$out" | grep -E 'FAIL|ERROR|error' | head -n 20
    [ -z "$counts" ] && echo "    (no 'N passed, N failed' line found)"
    status=1
    first_failures="$(printf '%s\n' "$out" | grep -E 'FAIL|ERROR|error' | head -n 5 | while IFS= read -r l; do printf '`%s`<br>' "$(md_cell "$l")"; done)"
    [ -z "$counts" ] && first_failures="${first_failures}no 'N passed, N failed' line found<br>"
    [ "$code" -ne 0 ] && first_failures="${first_failures}exit $code"
    failed_harness_rows="${failed_harness_rows}| \`$h\` | $p | $f | ${first_failures} |"$'\n'
  fi
  total_pass=$((total_pass + p)); total_fail=$((total_fail + f)); total_skip=$((total_skip + k))
done
printf '%-55s %6s %6s %6s\n' "TOTAL" "$total_pass" "$total_fail" "$total_skip"
echo
md "### Harnesses" "" "$total_pass passed, $total_fail failed, $total_skip skipped." ""
if [ -n "$failed_harness_rows" ]; then
  failed_parts+=("harnesses")
  md "| Harness | Passed | Failed | First failures |" "|---|---:|---:|---|"
  while IFS= read -r row; do [ -n "$row" ] && md "$row"; done <<< "$failed_harness_rows"
  md ""
fi

lc_args=()
if command -v luacheck >/dev/null 2>&1; then
  lc_dirs=(RavenquillExpedition*/ scripts)
  [ -d templates ] && lc_dirs+=(templates)
  lc_out="$(luacheck "${lc_dirs[@]}" --codes --formatter plain --no-color 2>&1)"
  warnings="$(printf '%s\n' "$lc_out" | grep -cE ':[0-9]+:[0-9]+: \(W')"
  errors="$(printf '%s\n' "$lc_out" | grep -cE ':[0-9]+:[0-9]+: \((E[0-9]+|W0[0-9][0-9]|W1[0-9][0-9])\)')"
  echo "luacheck: $warnings warnings, $errors errors (syntax / undefined globals)"
  printf '%s\n' "$lc_out" | grep -E ':[0-9]+:[0-9]+: \(W' | grep -vE ': \((W0[0-9][0-9]|W1[0-9][0-9])\)' | head -n 30
  if [ "$errors" -ne 0 ]; then
    printf '%s\n' "$lc_out" | grep -E ':[0-9]+:[0-9]+: \((E[0-9]+|W0[0-9][0-9]|W1[0-9][0-9])\)' | head -n 30
    status=1
  fi
  if [ -n "${GITHUB_ACTIONS:-}" ]; then
    printf '%s\n' "$lc_out" | sed -nE \
      -e 's/^([^:]+):([0-9]+):([0-9]+): \(((E[0-9]+|W0[0-9][0-9]|W1[0-9][0-9]))\) (.*)$/::error file=\1,line=\2,col=\3,title=luacheck \4::\6/p' \
      -e 't' \
      -e 's/^([^:]+):([0-9]+):([0-9]+): \((W[0-9]+)\) (.*)$/::warning file=\1,line=\2,col=\3,title=luacheck \4::\5/p'
  fi
  lc_args=(--luacheck "$warnings")
  md "### luacheck" "" "$warnings warnings, $errors errors." ""
  [ "$errors" -ne 0 ] && failed_parts+=("luacheck errors")
  if [ "$warnings" -ne 0 ] || [ "$errors" -ne 0 ]; then
    md "| Where | Code | Message |" "|---|---|---|"
    while IFS=$'\t' read -r file line code message; do
      md "| [$file:$line]($blob_base/$file#L$line) | $code | $(md_cell "$message") |"
    done < <(printf '%s\n' "$lc_out" | sed -nE 's/^([^:]+):([0-9]+):([0-9]+): \(([EW][0-9]+)\) (.*)$/\1\t\2\t\4\t\5/p')
    md ""
  fi
else
  echo "luacheck: not installed (n/a)"
fi

"$LUA" scripts/check-lua51.lua || { status=1; failed_parts+=("Lua 5.1 check"); }
if command -v luac5.1 >/dev/null 2>&1; then
  mapfile -t shipped < <("$LUA" scripts/check-lua51.lua --list)
  if luac5.1 -p "${shipped[@]}"; then echo "luac5.1 -p: ${#shipped[@]} files ok"; else status=1; failed_parts+=("luac5.1 -p"); fi
else
  echo "luac5.1: not installed (n/a; CI runs it)"
fi
echo

RQ_ARCH_SUMMARY="$summary_body" "$LUA" scripts/check-architecture.lua ${RQ_UPDATE:+--update} --checks "$total_pass" --skips "$total_skip" --skipnames "$skipnames" "${lc_args[@]}" || { status=1; failed_parts+=("architecture scorecard"); }

if [ -n "$summary_body" ]; then
  {
    if [ "$status" -eq 0 ]; then
      printf '## ✅ Tests passed\n\n'
    else
      printf '## ❌ Tests failed\n\n'
      if [ "${#failed_parts[@]}" -gt 0 ]; then
        printf 'Failed: %s\n\n' "$(IFS=,; printf '%s' "${failed_parts[*]}" | sed 's/,/, /g')"
      fi
    fi
    cat "$summary_body"
  } >> "$GITHUB_STEP_SUMMARY"
  rm -f "$summary_body"
fi
exit "$status"
