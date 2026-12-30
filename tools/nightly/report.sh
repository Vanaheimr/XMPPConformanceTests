#!/usr/bin/env bash
#
# Says out loud that a nightly went red: opens an issue, or adds a comment to
# the one that is still open. Called by the last job of nightly.yml.
#
# Why this exists: every scheduled nightly from 3 to 27 December 2026 was red,
# twenty-five of them, and a badge nobody looks at was all that said so.
#
# What decides is $LANES, the results as the workflow itself knows them. The
# failed steps and tests are looked up beside it and are a convenience: when
# GitHub does not hand them out, the report goes out without them.
#
# It never closes an issue. One green night does not say the reason is found,
# and whoever closes it has looked. The next red run then opens a new one.
#
# Expects:
#   GH_TOKEN            may read actions and write issues
#   GITHUB_REPOSITORY   owner/name
#   GITHUB_RUN_ID       the run to report on
#   GITHUB_RUN_ATTEMPT  which attempt of it (default 1)
#   GITHUB_SHA          the commit it ran on
#   LANES               toJSON(needs): { "<job>": { "result": "success", … }, … }
#   INFORMATIONAL       names of jobs that are reported but never the reason to
#                       report, separated by blanks

set -euo pipefail

: "${GH_TOKEN:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_RUN_ID:?}" "${GITHUB_SHA:?}" "${LANES:?}"

API="${GITHUB_API_URL:-https://api.github.com}"
SERVER="${GITHUB_SERVER_URL:-https://github.com}"
ATTEMPT="${GITHUB_RUN_ATTEMPT:-1}"
RUN_URL="$SERVER/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"

# How the open issue is found again. Not by its title, which somebody may
# improve, and only among those this workflow opened itself.
MARKER='<!-- nightly-report -->'
AUTHOR='github-actions[bot]'

# Everything but "success" counts: a lane that was skipped or ran into its time
# limit has measured nothing either.
red=$(jq -r --arg informational "${INFORMATIONAL:-}" '
          ($informational | split(" ")) as $i
          | to_entries[]
          | select(.key as $k | $i | index($k) | not)
          | select(.value.result != "success")
          | "\(.key) (\(.value.result))"' <<< "$LANES")

if [ -z "$red" ]; then
    echo "Nothing to report: every lane that counts is green."
    exit 0
fi

echo "Red:"
echo "$red"


# --- What failed -------------------------------------------------------------

# The jobs as the API sees them. Unlike $LANES it also tells that an
# informational lane failed, which `continue-on-error` hides in there.
jobs=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/attempts/$ATTEMPT/jobs?per_page=100" \
           --jq '.jobs[] | select(.conclusion != null and .conclusion != "success" and .conclusion != "skipped")
                         | [.id, .name, .conclusion, .html_url,
                            ([.steps[]? | select(.conclusion == "failure") | .name] | first // "-")]
                         | @tsv') || jobs=''

details()
{

    if [ -z "$jobs" ]; then
        printf '%s\n' "$red" | sed 's/^/- /'
        return
    fi

    local id name conclusion url step log lines

    while IFS=$'\t' read -r id name conclusion url step; do

        printf -- '- [%s](%s): %s, in the step "%s"\n' "$name" "$url" "$conclusion" "$step"

        # Not `gh api`: it refuses an answer with colour codes in it, and a
        # build log has those.
        log=$(curl --fail --silent --show-error --location --max-time 60 \
                   --header "Authorization: Bearer $GH_TOKEN" \
                   "$API/repos/$GITHUB_REPOSITORY/actions/jobs/$id/logs") || log=''

        # Failed tests, or else what the compiler said. The time stamp in front
        # and the duration behind go, so that the same failure reads the same.
        lines=$(sed -nE 's/^[^ ]+   Failed ([^ ].*) \[[^]]*\]\r?$/\1/p' <<< "$log" | sort -u)

        [ -n "$lines" ] ||
            lines=$(sed -nE 's#^[^ ]+ +(/[^ ]*/)?([^/]*: error [A-Z]+[0-9]+: .*)$#\2#p' <<< "$log" |
                        sed -E 's# *\[/[^]]*\]\r?$##' | sort -u)

        if [ -n "$lines" ]; then
            printf '\n  ```\n'
            head -n 15 <<< "$lines" | cut -c 1-200 | sed 's/`//g; s/^/  /'
            [ "$(wc -l <<< "$lines")" -le 15 ] || printf '  … and %d more\n' "$(($(wc -l <<< "$lines") - 15))"
            printf '  ```\n\n'
        fi

    done <<< "$jobs"

}

report=$(mktemp)
trap 'rm -f "$report"' EXIT

{
    printf '[Run %s](%s) on %s is red.\n\n' "$GITHUB_RUN_ID" "$RUN_URL" "$GITHUB_SHA"
    details
} > "$report"


# --- Where it goes -----------------------------------------------------------

# A look-up that fails ends this here and turns the job red. Going on would
# open a second issue beside the first.
issue=$(gh api --method GET "repos/$GITHUB_REPOSITORY/issues" \
            -f state=open -f creator="$AUTHOR" -F per_page=100 |
        jq -r --arg marker "$MARKER" '
            [.[] | select(.pull_request == null)
                 | select(.body // "" | contains($marker))
                 | .number] | min // empty')

if [ -n "$issue" ]; then

    gh issue comment "$issue" --repo "$GITHUB_REPOSITORY" --body-file "$report"

else

    {
        printf '\nThe names of the lanes and what a red one means stand in `.github/workflows/nightly.yml`; '
        printf 'the peer logs are among the artifacts of the run. "Far sides at upstream" is '
        printf 'informational and never the reason for this issue.\n\n'
        printf 'Further red runs are added below. Close this once the reason is found: '
        printf 'the next red run then opens a new one.\n\n%s\n' "$MARKER"
    } >> "$report"

    gh issue create --repo "$GITHUB_REPOSITORY" --title "The nightly is red" --body-file "$report"

fi
