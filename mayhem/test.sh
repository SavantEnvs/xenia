#!/usr/bin/env bash
#
# mayhem/test.sh — run upstream's xenia-base + xenia-vfs Catch2 tests (utf8 path handling, memory
# copy/swap helpers, chrono conversions, threading primitives: fences, events, semaphores, mutants,
# threads, TLS, sleep; STFS on-disk structures), built by mayhem/build.sh with normal flags. Every
# Catch2 REQUIRE is a known-answer assertion; counts come from Catch2's JUnit report, so a runner
# that produces no report counts as a failure.
#
# Excluded, exactly as upstream's Linux CI does (.drone.star xenia_base_tests_filters): the
# "Wait on Timer", "Wait on Multiple Timers" and "HighResolutionTimer" cases, which upstream
# filters out as broken/timing-dependent on Linux (xenia issue #2036). 52 of the 55 cases run.
# Written as Catch2's `~"name"` (the same exclusion as upstream's `exclude:"name"`), because this
# Catch2 ignores the quoted `exclude:` form when it is split over several arguments.
#
# Not run: xenia-cpu-ppc-tests. It executes PPC instruction tests (src/xenia/cpu/ppc/testing/*.s)
# that must first be assembled with a PowerPC cross binutils (xenia-build gentests), and it runs them
# through a full cpu::Processor with the x64 JIT backend and HIR passes, which this build does not
# compile (only the parsers the harnesses reach are built). Upstream's Linux CI does not run it either.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SRC:=/mayhem}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

RUNNER="$SRC/mayhem/out/xenia-tests"
if [ ! -x "$RUNNER" ]; then
  echo "test.sh: $RUNNER missing — run mayhem/build.sh first" >&2
  emit_ctrf catch2 0 1
  exit 1
fi

report="$(mktemp "${TMPDIR:-/tmp}/xenia-tests-XXXXXX.xml")"
"$RUNNER" --reporter junit --out "$report" \
  '~"Wait on Timer"' '~"Wait on Multiple Timers"' '~"HighResolutionTimer"'
rc=$?
tests=$(grep -o '<testsuite [^>]*' "$report" | grep -o ' tests="[0-9]*"' | grep -o '[0-9]*' | head -1)
fails=$(grep -o '<testsuite [^>]*' "$report" | grep -o ' failures="[0-9]*"' | grep -o '[0-9]*' | head -1)
errs=$(grep -o '<testsuite [^>]*' "$report" | grep -o ' errors="[0-9]*"' | grep -o '[0-9]*' | head -1)
skips=$(grep -o '<testsuite [^>]*' "$report" | grep -o ' skipped="[0-9]*"' | grep -o '[0-9]*' | head -1)
rm -f "$report"
tests=${tests:-0}; fails=${fails:-0}; errs=${errs:-0}; skips=${skips:-0}
failed=$(( fails + errs ))
passed=$(( tests - failed - skips ))
# No report, no test cases, or a non-zero runner exit is a failure of the suite.
if [ "$tests" -eq 0 ] || { [ "$rc" -ne 0 ] && [ "$failed" -eq 0 ]; }; then failed=$(( failed + 1 )); fi
[ "$passed" -lt 0 ] && passed=0
emit_ctrf catch2 "$passed" "$failed" "$skips"
