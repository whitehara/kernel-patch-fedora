#!/bin/bash
# Detects new kernel build candidates on Koji, runs kernel-mock.sh -t (patch application test) in a dedicated
# git worktree, then records and reports the result under results/autocheck/. Meant for periodic runs
# (systemd user timer etc.).
#
# Automation stops at testing and reporting. It never edits HISTORY.md, commits, tags or pushes (releasing is a
# human decision). What gets tested is what is committed on the local main (the dedicated worktree is created
# from main). The main working tree and HEAD are never touched.
#
# Usage: auto-check.sh [--dry-run] [--only NVR] [-H HISTORY.md] [--forget NVR]
#   --dry-run       lock, extract candidates, filter by state and create the worktree, then print the targets and
#                   exit (no mock run, no state.tsv / last-run.txt / notification)
#   --only NVR      test only the given NVR, without state filtering or a Koji query
#   -H HISTORY.md   HISTORY.md passed to koji-candidates.sh (for testing)
#   --forget NVR    append a reset line to state.tsv and exit (treat the NVR as untested again)
#
# Exit codes: 0=nothing new / all passed  1=some failed  2=koji-error / infra error
#             3=busy or deferred  64=usage error
#
# State is kept in results/autocheck/state.tsv (append only): <ISO8601>\t<NVR>\t<STATUS>\t<SHA of main>\t<RUNID>
# STATUS: testing / passed / failed / error / aborted / reset. The last line of an NVR is its current state.
# Reporting: last-run.txt (overwritten every time). A webhook is sent only when DISCORD_WEBHOOK_URL is set in
# ~/.config/kernel-autocheck/env.
#
# kernel-mock.sh is called once per NVR: failures such as an SRPM download error do not show up in
# failed_tests.log, so without checking the exit code per NVR they would be mistaken for passed.

set -o pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
REPO_ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
RESULTS="$REPO_ROOT/results"
AUTO="$RESULTS/autocheck"
STATE="$AUTO/state.tsv"
LAST_RUN="$AUTO/last-run.txt"
RUNS_DIR="$AUTO/runs"
LOCK_FILE="$AUTO/lock"
CNK_LOCK_FILE="$RESULTS/.check-new-kernel.lock"
WT="${XDG_CACHE_HOME:-$HOME/.cache}/kernel-patch-fedora-autocheck/wt"
ENV_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/kernel-autocheck/env"
NVR_RE='^[0-9]+\.[0-9]+\.[0-9]+-[0-9]+\.fc[0-9]+$'
KEEP_RUNS=30

usage() {
    sed -n '/^# Usage:/,/^# State is kept/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
}

DRY_RUN=false
ONLY=""
FORGET=""
HISTORY_OVERRIDE=""
while [ $# -gt 0 ]; do
    case $1 in
        --dry-run) DRY_RUN=true ;;
        --only)    [ $# -ge 2 ] || { usage >&2; exit 64; }; ONLY=$2; shift ;;
        --forget)  [ $# -ge 2 ] || { usage >&2; exit 64; }; FORGET=$2; shift ;;
        -H)        [ $# -ge 2 ] || { usage >&2; exit 64; }; HISTORY_OVERRIDE=$2; shift ;;
        -h|--help) usage; exit 0 ;;
        *)         echo "unknown option: $1" >&2; usage >&2; exit 64 ;;
    esac
    shift
done
for v in "$ONLY" "$FORGET"; do
    if [ -n "$v" ] && ! [[ $v =~ $NVR_RE ]]; then
        echo "invalid NVR (expected like 7.2.7-100.fc43): $v" >&2
        exit 64
    fi
done
if [ -n "$HISTORY_OVERRIDE" ]; then
    HISTORY_OVERRIDE=$(realpath -e -- "$HISTORY_OVERRIDE") || { echo "HISTORY file not found" >&2; exit 64; }
fi
case $WT in
    */kernel-patch-fedora-autocheck/wt) ;;
    *) echo "refusing unexpected worktree path: $WT" >&2; exit 2 ;;
esac

RUNID=$(date +%Y%m%d-%H%M%S)
RUN_DIR="$RUNS_DIR/$RUNID"
RUN_LOG="$RUN_DIR/run.log"
TARGETS=()
ATTENTION=()
WAITING_RELEASE=()
WAITING_FIX=()
DEFERRED=()
declare -A RESULT
TEST_PID=""
TERMINATED=false
WT_CREATED=false
TESTING_STARTED=false
ABORT_MARKED=false

now_iso() { date +%Y-%m-%dT%H:%M:%S%z; }

state_append() {
    if ! { printf '%s\t%s\t%s\t%s\t%s\n' "$(now_iso)" "$1" "$2" "$MAIN_SHA" "$RUNID" >> "$STATE"; } 2>/dev/null; then
        echo "WARNING: cannot append to $STATE ($1 $2)" >&2
        return 1
    fi
}

# Prints "<status>\t<sha>" (nothing if there is no record)
state_last() {
    [ -f "$STATE" ] || return 0
    awk -F'\t' -v n="$1" '$2 == n { s = $3; h = $4 } END { if (s != "") print s "\t" h }' "$STATE"
}

# Number of aborted lines after the last reset/passed/failed/error line
aborted_streak() {
    if [ ! -f "$STATE" ]; then echo 0; return; fi
    awk -F'\t' -v n="$1" '
        $2 == n {
            if ($3 == "reset" || $3 == "passed" || $3 == "failed" || $3 == "error") c = 0
            else if ($3 == "aborted") c++
        }
        END { print c + 0 }' "$STATE"
}

notify() {
    $DRY_RUN && return 0
    [ -r "$ENV_FILE" ] || return 0
    local url body
    url=$(. "$ENV_FILE" >/dev/null 2>&1; printf '%s' "${DISCORD_WEBHOOK_URL:-}")
    [ -n "$url" ] || return 0
    body=$(printf '%s' "$1" | python3 -c 'import json,sys; print(json.dumps({"content": sys.stdin.read()[:1900]}))') || return 0
    # Keep the URL out of argv (it would be visible in ps)
    if ! printf 'url = "%s"\n' "$url" \
         | curl -fsS -m 30 -K - -H 'Content-Type: application/json' -d "$body" >/dev/null 2>&1; then
        echo "WARNING: webhook POST failed" >&2
    fi
}

# write_last_run <result> <next action>
write_last_run() {
    $DRY_RUN && return 0
    local tmp="$LAST_RUN.tmp.$$" n
    {
        echo "Date: $(now_iso)"
        echo "RUNID: $RUNID"
        echo "Result: $1"
        echo "Target NVRs: ${TARGETS[*]:-none}"
        for n in "${TARGETS[@]}"; do
            [ -n "${RESULT[$n]}" ] && echo "  $n: ${RESULT[$n]}"
        done
        [ -d "$RUN_DIR" ] && echo "Log: $RUN_DIR"
        echo "Next action: $2"
        [ ${#DEFERRED[@]} -gt 0 ] && echo "Deferred (mock running): ${DEFERRED[*]}"
        [ ${#ATTENTION[@]} -gt 0 ] && echo "Needs attention (aborted repeatedly): ${ATTENTION[*]}"
        [ ${#WAITING_RELEASE[@]} -gt 0 ] && echo "Awaiting release (passed, not in HISTORY.md): ${WAITING_RELEASE[*]}"
        [ ${#WAITING_FIX[@]} -gt 0 ] && echo "Awaiting fix (failed, main unchanged): ${WAITING_FIX[*]}"
        true
    } > "$tmp"
    mv -f "$tmp" "$LAST_RUN" || echo "WARNING: cannot write $LAST_RUN" >&2
}

summary_text() {
    local n
    echo "[kernel-autocheck] $1"
    for n in "${TARGETS[@]}"; do
        [ -n "${RESULT[$n]}" ] && echo "  $n: ${RESULT[$n]}"
    done
    [ ${#DEFERRED[@]} -gt 0 ] && echo "Deferred (mock running): ${DEFERRED[*]}"
    [ ${#ATTENTION[@]} -gt 0 ] && echo "Needs attention (aborted repeatedly): ${ATTENTION[*]}"
    return 0
}

# Match only command lines that start with kernel-mock.sh (not processes that merely contain the string)
manual_mock_running() {
    pgrep -f '^(/bin/bash |/usr/bin/bash |bash )?[^ ]*kernel-mock\.sh( |$)' >/dev/null
}

# The root-owned mock backend survives a few seconds after the user-side wrapper (comm=mock) dies on TERM.
# Match only command lines starting with "<...>/python3 -tt <...>/libexec/mock/mock " (not mere substrings)
mock_backend_running() {
    pgrep -f '^[^ ]*/python3 -tt [^ ]*/libexec/mock/mock ' >/dev/null
}

is_busy() {
    manual_mock_running && return 0
    pgrep -x mock >/dev/null && return 0
    mock_backend_running && return 0
    return 1
}

# filter_targets <write state: true|false>. Input: $CANDIDATES. Output: TARGETS ATTENTION WAITING_*
filter_targets() {
    local write=$1 nvr status sha streak
    TARGETS=(); ATTENTION=(); WAITING_RELEASE=(); WAITING_FIX=()
    while IFS= read -r nvr; do
        [ -n "$nvr" ] || continue
        if ! [[ $nvr =~ $NVR_RE ]]; then
            echo "WARNING: ignoring candidate with unexpected NVR format: $nvr" >&2
            continue
        fi
        IFS=$'\t' read -r status sha < <(state_last "$nvr")
        case $status in
            ""|reset|error)
                TARGETS+=("$nvr") ;;
            passed)
                WAITING_RELEASE+=("$nvr") ;;
            failed)
                if [ "$sha" = "$MAIN_SHA" ]; then WAITING_FIX+=("$nvr"); else TARGETS+=("$nvr"); fi ;;
            testing|aborted)
                streak=$(aborted_streak "$nvr")
                if [ "$status" = testing ]; then
                    streak=$((streak + 1))
                    $write && state_append "$nvr" aborted
                fi
                if [ "$streak" -ge 2 ]; then ATTENTION+=("$nvr"); else TARGETS+=("$nvr"); fi ;;
        esac
    done <<< "$CANDIDATES"
}

setup_worktree() {
    mkdir -p "$(dirname "$WT")" || return 1
    if [ -e "$WT" ] || git -C "$REPO_ROOT" worktree list --porcelain | grep -qxF "worktree $WT"; then
        git -C "$REPO_ROOT" worktree remove --force "$WT" >/dev/null 2>&1 || rm -rf -- "$WT"
    fi
    git -C "$REPO_ROOT" worktree prune
    local err
    err=$(git -C "$REPO_ROOT" worktree add --detach "$WT" main 2>&1) || { echo "$err" >&2; return 1; }
    WT_CREATED=true
}

remove_worktree() {
    $WT_CREATED || return 0
    git -C "$REPO_ROOT" worktree remove --force "$WT" >/dev/null 2>&1 || rm -rf -- "$WT"
    git -C "$REPO_ROOT" worktree prune
    WT_CREATED=false
}

on_signal() {
    if [ -n "$TEST_PID" ] && kill -0 "$TEST_PID" 2>/dev/null; then
        TERMINATED=true
        kill -TERM -- "-$TEST_PID" 2>/dev/null
    else
        exit 143
    fi
}

cleanup() {
    local rc=$? n last
    trap - EXIT
    if ! $DRY_RUN && $TESTING_STARTED; then
        for n in "${TARGETS[@]}"; do
            last=$(state_last "$n" | cut -f1)
            if [ "$last" = testing ]; then
                state_append "$n" aborted
                RESULT[$n]=aborted
                ABORT_MARKED=true
            fi
        done
        if $ABORT_MARKED; then
            write_last_run "interrupted" "The automatic test was interrupted (aborted). It is retried on the next run. If mock processes remain, wait for them to exit"
            notify "$(summary_text 'interrupted (aborted)')"
        fi
    fi
    remove_worktree
    if ! $DRY_RUN && [ -d "$RUNS_DIR" ]; then
        ls -1 "$RUNS_DIR" | sort | head -n "-$KEEP_RUNS" | while IFS= read -r d; do
            [ -n "$d" ] && rm -rf -- "${RUNS_DIR:?}/$d"
        done
    fi
    exit $rc
}

# run_one <NVR>: sets RESULT[<NVR>] to passed / failed / error
run_one() {
    local nvr=$1 rc failed=false
    printf '%s\n#EOF\n' "$nvr" > "$WT/build-script/support-vers"
    mkdir -p "$WT/results"
    rm -f "$WT/results/failed_tests.log"
    # Running an hours-long test without being able to record state would retest it every time
    if ! state_append "$nvr" testing; then
        RESULT[$nvr]=error
        echo "=== $(now_iso) skip $nvr: cannot record state ===" >> "$RUN_LOG"
        return 0
    fi
    echo "=== $(now_iso) start $nvr ===" >> "$RUN_LOG"

    # Output goes to run.log only (do not flood the journal)
    setsid -w bash -c 'cd "$1/build-script" || exit 1
                       set -o pipefail
                       # The mock LVM pool is now 100G (300M metadata). With 50G, 8 parallel jobs exceeded 90%, so 5 was used; back to 8
                       NUM_PARALLEL=8 nice -n 19 ionice -c3 ./kernel-mock.sh -t 2>&1 | tee -a "$2" >/dev/null' _ "$WT" "$RUN_LOG" &
    TEST_PID=$!
    wait "$TEST_PID"
    rc=$?
    if $TERMINATED; then
        wait "$TEST_PID" 2>/dev/null
        TEST_PID=""
        return 0
    fi
    TEST_PID=""

    if [ -s "$WT/results/failed_tests.log" ]; then
        cat "$WT/results/failed_tests.log" >> "$RUN_DIR/failed_tests.log"
        awk '{ print $1 }' "$WT/results/failed_tests.log" | grep -qFx "$nvr" && failed=true
    fi
    if $failed; then
        RESULT[$nvr]=failed
    elif [ "$rc" -eq 0 ]; then
        RESULT[$nvr]=passed
    else
        RESULT[$nvr]=error
    fi
    state_append "$nvr" "${RESULT[$nvr]}" || echo "WARNING: result of $nvr (${RESULT[$nvr]}) was not recorded; it will be retested" >&2
    rm -f "$WT/results/kernel-"*.src.rpm
    echo "=== $(now_iso) end $nvr: ${RESULT[$nvr]} (rc=$rc) ===" >> "$RUN_LOG"
}

# ---- main ----
mkdir -p "$AUTO" "$RUNS_DIR" || { echo "cannot create $AUTO" >&2; exit 2; }
MAIN_SHA=$(git -C "$REPO_ROOT" rev-parse --verify -q main) || { echo "branch 'main' not found" >&2; exit 2; }

if [ -n "$FORGET" ]; then
    state_append "$FORGET" reset || exit 2
    echo "reset: $FORGET"
    exit 0
fi

exec 8>"$LOCK_FILE"
if ! flock -n 8; then
    echo "busy: another auto-check is running (lock: $LOCK_FILE)"
    exit 3
fi
exec 9>"$CNK_LOCK_FILE"
if ! flock -n 9; then
    echo "busy: check-new-kernel.sh is running (lock: $CNK_LOCK_FILE)"
    exit 3
fi

if ! { : >> "$STATE"; } 2>/dev/null; then
    echo "infra-error: cannot write $STATE" >&2
    exit 2
fi

trap cleanup EXIT
trap on_signal TERM INT HUP

BUSY=false
is_busy && BUSY=true

if [ -n "$ONLY" ]; then
    CANDIDATES=$ONLY
else
    KC_ARGS=()
    [ -n "$HISTORY_OVERRIDE" ] && KC_ARGS=(-H "$HISTORY_OVERRIDE")
    KC_OUT=$("$SCRIPT_DIR/koji-candidates.sh" "${KC_ARGS[@]}")
    KC_RC=$?
    if [ "$KC_RC" -ne 0 ]; then
        if [ "$KC_RC" -eq 2 ]; then KIND=koji-error; else KIND="infra-error(koji-candidates.sh rc=$KC_RC)"; fi
        write_last_run "$KIND" "Failed to query Koji. It is retried on the next run. If it persists, check connectivity to koji"
        notify "$(summary_text "$KIND")"
        echo "$KIND"
        exit 2
    fi
    CANDIDATES=$(grep '^CANDIDATE: ' <<<"$KC_OUT" | sed 's/^CANDIDATE: //')
fi

if [ -n "$ONLY" ]; then
    TARGETS=("$ONLY")
else
    WRITE=true
    { $DRY_RUN || $BUSY; } && WRITE=false
    filter_targets $WRITE
fi

busy_exit() {
    if [ ${#TARGETS[@]} -gt 0 ]; then
        write_last_run "deferred" "Deferred because a manual kernel-mock.sh / mock is running. Tested on the next run after it finishes"
        notify "$(summary_text 'deferred (mock running)')"
    fi
    echo "busy: kernel-mock.sh / mock is running (targets: ${TARGETS[*]:-none})"
    exit 3
}

$BUSY && busy_exit

if [ ${#TARGETS[@]} -eq 0 ]; then
    write_last_run "nothing new" "No action needed"
    [ ${#ATTENTION[@]} -gt 0 ] && notify "$(summary_text 'needs attention (aborted repeatedly)')"
    echo "nothing new"
    [ ${#ATTENTION[@]} -gt 0 ] && echo "Needs attention (aborted repeatedly): ${ATTENTION[*]}"
    [ ${#WAITING_RELEASE[@]} -gt 0 ] && echo "Awaiting release (passed, not in HISTORY.md): ${WAITING_RELEASE[*]}"
    [ ${#WAITING_FIX[@]} -gt 0 ] && echo "Awaiting fix (failed, main unchanged): ${WAITING_FIX[*]}"
    exit 0
fi

# Check again that no manual mock started during the Koji query (up to 15 minutes)
is_busy && busy_exit

if ! setup_worktree; then
    write_last_run "infra-error" "Failed to create the worktree ($WT). Run git worktree prune, then retry"
    notify "$(summary_text 'infra-error (worktree creation failed)')"
    echo "infra-error: worktree setup failed"
    exit 2
fi

if $DRY_RUN; then
    printf '%s\n#EOF\n' "${TARGETS[0]}" > "$WT/build-script/support-vers"
    echo "[dry-run] main=$MAIN_SHA worktree=$WT"
    echo "[dry-run] test targets: ${TARGETS[*]}"
    echo "[dry-run] support-vers in the worktree (rewritten per NVR; first one shown):"
    sed 's/^/    /' "$WT/build-script/support-vers"
    [ ${#ATTENTION[@]} -gt 0 ] && echo "[dry-run] Needs attention (aborted repeatedly): ${ATTENTION[*]}"
    exit 0
fi

mkdir -p "$RUN_DIR"
TESTING_STARTED=true
write_last_run "running" "Wait for the test to finish. See run.log in the log directory for progress"
notify "$(summary_text 'test started')"

for nvr in "${TARGETS[@]}"; do
    # A test takes hours per NVR. Check again that no manual kernel-mock.sh has started before each one, and if it
    # has, defer the rest without writing state (mock chroot names are shared).
    # A window (TOCTOU) between this check and the launch remains.
    if [ ${#DEFERRED[@]} -gt 0 ] || manual_mock_running; then
        DEFERRED+=("$nvr")
        continue
    fi
    run_one "$nvr"
    $TERMINATED && break
done

if $TERMINATED; then
    exit 143
fi

ANY_FAILED=false
ANY_ERROR=false
for n in "${TARGETS[@]}"; do
    case ${RESULT[$n]} in
        failed) ANY_FAILED=true ;;
        error)  ANY_ERROR=true ;;
    esac
done

if $ANY_FAILED; then
    OVERALL=failed
    ACTION="Investigate failed NVRs with kernel-mock.sh -d and fix the patches (see failed_tests.log). Committing the fix to main triggers a retest. If the cause was infrastructure (mock, network), run build-script/auto-check.sh --forget <NVR> to mark it untested"
    EXIT_CODE=1
elif $ANY_ERROR; then
    OVERALL=error
    ACTION="Infrastructure problem such as an SRPM download failure. It is retried on the next run (manually: --only <NVR>)"
    EXIT_CODE=2
elif [ ${#DEFERRED[@]} -gt 0 ]; then
    OVERALL="partially deferred"
    ACTION="The remaining NVRs were deferred because a manual kernel-mock.sh started. Tested on the next run after it finishes"
    EXIT_CODE=3
else
    OVERALL=passed
    ACTION="Patches applied to all NVRs. After user approval, release: update HISTORY.md, commit, tag (kernel-release)"
    EXIT_CODE=0
fi

write_last_run "$OVERALL" "$ACTION"
notify "$(summary_text "$OVERALL")"
summary_text "$OVERALL"
echo "Next action: $ACTION"
exit $EXIT_CODE
