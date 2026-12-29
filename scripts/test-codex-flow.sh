#!/bin/bash
# Compile the real panel against a manually driven planner. The shipping
# runner is deliberately absent. No network, login or AX work. The
# --picker check shows a temporary native file sheet, then cancels it.
# Interactive suites such as --one-phrase use only their own panels and
# alerts. --image uses local Vision on a generated PNG without screen capture.
# --draft-keys opens and cancels this fixture's native sheets. Simulated
# selection callbacks exercise real writes only within a private directory.
# --summon-expiry, --once-expiry and --guidance-expiry each wait a real 90 seconds.
# --native-dock is opt-in only, excluded from --all. It moves the pointer
# on two owned test windows and requires an idle Mac with existing access.
set -euo pipefail
cd "$(dirname "$0")/.."
# --all builds once, then runs each suite with an independent temporary
# home and process. The expiry checks use elapsed time.
options=(--screen-recovery --progress-position --phrase-safety --compact-note --full-phrase --collection --panel-phrase --excerpt-merge --excerpt-voice --panel-actions --active-time --excerpt --writing-style --return-progress --spoken-guidance --guidance-expiry --button-preview --draft-keys --image --one-phrase --examples --compact-pause --auto-compact --spoken-steps --windows --drafts --compact --summon --summon-expiry --once-expiry --picker --expiry --keys --pause --items --entry)
valid=false
compile=(-parse-as-library)
if [[ $# == 0 || ( $# == 1 && "$1" == --all ) ]]; then
    valid=true
elif [[ $# == 1 && "$1" == --native-dock ]]; then
    valid=true
    compile+=(-D XYZLCU_NATIVE_DOCK scripts/fixtures/PointerHoldFixture.swift)
elif [[ $# == 1 ]]; then
    for flag in "${options[@]}"; do
        if [[ "$1" == "$flag" ]]; then valid=true; fi
    done
fi
if [[ "$valid" != true ]]; then
    echo "Usage: bash scripts/test-codex-flow.sh [--all|--native-dock|$(IFS='|'; echo "${options[*]}")]" >&2
    exit 2
fi
tmp=$(cd "${TMPDIR:-/tmp}" && pwd -P)
work=$(mktemp -d "$tmp/xyzlcu-flow.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
ui=Integrations/AgentControlCenter
app="$work/Flow.app"
mkdir -p "$app/Contents/MacOS"
cp -R "$ui/Resources" "$app/Contents/"
cp "$ui/Info.plist" "$app/Contents/"
plutil -replace CFBundleIdentifier -string com.xyztech.xyzlcu.quick.offline-test "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string Flow "$app/Contents/Info.plist"
swiftc "${compile[@]}" -swift-version 6 -warnings-as-errors -target "$(uname -m)-apple-macos13" \
    Sources/IdentityProof/{StrictJSON,QuickActionPolicy,QuickCodexEvents,QuickCodexDraft,QuickTextSource,QuickCodexPlan,CommandDeadline,OCRRecognitionBudget,VisionOCRPolicy,VisionTextRecognition,QuickImageSource}.swift \
    "$ui"/{L10n,QuickActionImageSample,QuickActionDock,QuickActionView,QuickActionTaskView,QuickActionCompact,QuickActionWindowSearch,QuickActionWritingStyle,QuickActionExcerptReview,QuickActionCollection,QuickActionClient,QuickActionTextImport,QuickActionTextEntry,QuickActionController}.swift \
    scripts/fixtures/{QuickActionFlowFixture,QuickImageChecks,QuickWritingPauseChecks,QuickEditingKeyChecks,QuickSummonChecks,QuickCompactChecks,QuickDraftWorkspaceChecks,QuickWindowSearchChecks}.swift -o "$app/Contents/MacOS/Flow"
codesign --force --sign - "$app"

run_suite() {
    local directory="$work/${1:-flow}"
    local expected
    mkdir -m 700 "$directory" "$directory/home" "$directory/temp" || return 1
    env -i HOME="$directory/home" CFFIXED_USER_HOME="$directory/home" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
        TMPDIR="$directory/temp/" LANG=en_US.UTF-8 XYZLCU_AUTOSTART=0 XYZLCU_DAEMON=0 \
        "$app/Contents/MacOS/Flow" "$@" | tee "$directory/result" || return 1
    # An AppKit modal loop can end a test process early with status zero.
    case "${1:-}" in
        --panel-actions) expected='^RESULT 4 panel action scenarios, 2 synthetic requests, no CLI or AX target$' ;;
        --active-time) expected='^PASS two waits excluded, in-flight work counted, one stop identity, retained item one after Stop$' ;;
        --compact-note) expected='^RESULT 6 compact note scenarios, 12 synthetic requests, no CLI or AX target$' ;;
        --full-phrase) expected='^RESULT 12 full phrase scenarios, 6 synthetic requests, no CLI or AX target$' ;;
        --collection) expected='^RESULT 11 collection scenarios, 1 synthetic request, no CLI or AX target$' ;;
        --panel-phrase) expected='^RESULT 6 panel phrase scenarios, 4 synthetic requests, no CLI or AX target$' ;;
        --excerpt-merge) expected='^RESULT 9 excerpt merge scenarios, 1 synthetic request, owned files only$' ;;
        --excerpt-voice) expected='^RESULT 11 excerpt voice scenarios, 3 synthetic requests, no CLI or AX target$' ;;
        --excerpt) expected='^RESULT 6 excerpt scenarios, 1 synthetic request, no CLI or AX target$' ;;
        --writing-style) expected='^RESULT 9 writing style scenarios, 7 synthetic requests, no CLI or AX target$' ;;
        --return-progress) expected='^RESULT 8 guidance return scenarios, 22 synthetic requests, no CLI or AX target$' ;;
        --spoken-guidance) expected='^RESULT 8 spoken guidance scenarios, 5 synthetic requests, no CLI or AX target$' ;;
        --guidance-expiry) expected='^PASS guidance countdown 1:30, 1:00, 0:59, 0:01, expired after .* still paused, no additional request$' ;;
        --button-preview) expected='^RESULT 6 button preview scenarios, 14 synthetic requests, no CLI or AX target$' ;;
        --draft-keys) expected='^RESULT 7 draft key scenarios, 0 synthetic requests, owned files only$' ;;
        --image) expected='^RESULT 7 image scenarios, 1 synthetic request, no capture or CLI$' ;;
        --phrase-safety) expected='^RESULT 7 phrase safety scenarios, 1 synthetic request, no CLI or AX target$' ;;
        --one-phrase) expected='^RESULT 7 one phrase scenarios, 6 synthetic requests, no CLI or AX target$' ;;
        --examples) expected='^RESULT 8 example scenarios, 4 synthetic requests, no CLI or AX target$' ;;
        --compact-pause) expected='^RESULT 6 compact pause scenarios, 13 synthetic requests, no CLI or AX target$' ;;
        --auto-compact) expected='^RESULT 9 automatic progress scenarios, 12 synthetic requests, no CLI or AX target$' ;;
        --spoken-steps) expected='^RESULT 10 spoken step scenarios, 6 synthetic requests, no CLI or AX target$' ;;
        --windows) expected='^RESULT 9 window search scenarios, 0 synthetic requests, no AX target$' ;;
        --drafts) expected='^RESULT 9 switching scenarios, 5 synthetic requests, no files or CLI$' ;;
        --screen-recovery) expected='^RESULT 10 screen scenarios, 1 synthetic request, no system input$' ;;
        --progress-position) expected='^RESULT 18 position scenarios, 3 synthetic requests, no CLI or AX target$' ;;
        --native-dock) expected='^RESULT 2 native docking drags, pointer restored, no CLI or planner$' ;;
        --compact) expected='^RESULT 6 compact scenarios, 9 synthetic requests, no global input or CLI$' ;;
        --summon) expected='^RESULT 8 summon scenarios, 5 synthetic requests, no global shortcut or CLI$' ;;
        --once-expiry) expected='^PASS one-shot countdown 1:30, 1:00, 0:59, 0:01, expired after .* late text sent no request$' ;;
        --summon-expiry) expected='^PASS phrase countdown 1:30, 1:00, 0:59, 0:01, expired after .* late text sent no request$' ;;
        --picker) expected='^PASS native sheet opened and cancelled,' ;;
        --expiry) expected='^PASS hidden follow-up countdown 20, 19, 1, expired at ' ;;
        --keys) expected='^RESULT 4 editing scenarios, 4 synthetic requests, private boards only$' ;;
        --pause) expected='^RESULT 2 native pause scenarios, 3 synthetic requests, no CLI or AX target$' ;;
        --items) expected='^PASS active item checkbox, phrase, hidden progress, quit keep, stop at 2/3, late reply refused and exact export$' ;;
        --entry) expected='^RESULT 6 source scenarios, 1 synthetic request, no general pasteboard or CLI$' ;;
        *) expected='^RESULT [1-9][0-9]* scenarios passed, [1-9][0-9]* synthetic requests, no CLI or AX target$' ;;
    esac
    if ! tail -n 1 "$directory/result" | grep -Eq "$expected"; then
        echo "Flow did not report completion for ${1:-the offline suite}." >&2
        return 1
    fi
}
if [[ "${1:-}" == --all ]]; then
    # Losing key focus can legitimately stop a countdown. Keep its failure,
    # then run the independent suites without re-arming or retrying anything.
    failures=""
    run_suite || failures=" default"
    for flag in "${options[@]}"; do
        echo "SUITE $flag"
        run_suite "$flag" || failures="$failures $flag"
    done
    if [[ -n "$failures" ]]; then
        echo "FAILED offline suites:$failures" >&2
        exit 1
    fi
    echo "COMPLETE $((1 + ${#options[@]})) offline suites"
else
    run_suite "$@"
fi
