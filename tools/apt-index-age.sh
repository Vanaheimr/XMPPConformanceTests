# Sourced by tools/prosody/setup.sh and tools/ejabberd/setup.sh - not run on
# its own.
#
# Why it exists (D146): both setups fetch their far side with "apt-get
# download", which needs no root - and therefore also never refreshes the
# package index. It takes whatever version the index named the last time
# somebody with root ran "apt-get update". In WSL that can be weeks ago.
#
# It was. From 1 December 2026 Debian shipped Prosody 13.0.1-1+deb13u2 and u3,
# with the patches of advisory 2026_8112eaa9, and the nightly measured them.
# WSL's index still named u1, so a local run measured a Prosody without them:
# green on a round the nightly had been red on for a week, and the setup said
# "Prosody 13.0.1-1+deb13u1" in a line nobody compares with anything.
#
# The check asks the one index that matters for that: trixie-security, whose
# InRelease carries the date it was published. Not the file's mtime - apt sets
# that from the server, so a fresh fetch of an old release looks old, and the
# other way round. Two days is short enough to catch a security update in the
# week it lands, and long enough not to nag on every run.
#
# A warning, not a failure: an old index still sets up a working far side, and
# the CI containers run "apt-get update" before every setup, so they never see
# it. It is for the developer's machine, and it says how to fix it.

APT_INDEX_MAX_AGE_DAYS="${APT_INDEX_MAX_AGE_DAYS:-2}"

warn_if_the_apt_index_is_old() {

    local release published age_days
    release="$(ls /var/lib/apt/lists/*debian-security*trixie-security*_InRelease 2>/dev/null | head -1 || true)"

    if [ -z "$release" ]; then
        echo "   WARNING: there is no package index for trixie-security, so the far side"
        echo "            comes without Debian's security updates. Refresh it with root:"
        echo "                sudo apt-get update"
        echo "            or, from Windows:  wsl -u root apt-get update"
        return 0
    fi

    published="$(sed -n 's/^Date: //p' "$release" | head -1)"
    if [ -z "$published" ]; then
        return 0
    fi

    age_days=$(( ( $(date +%s) - $(date -d "$published" +%s) ) / 86400 ))

    if [ "$age_days" -ge "$APT_INDEX_MAX_AGE_DAYS" ]; then
        echo "   WARNING: the package index for trixie-security is $age_days days old"
        echo "            (published $published). The far side set up from it may lack"
        echo "            security updates that the nightly already measures. Refresh it:"
        echo "                sudo apt-get update"
        echo "            or, from Windows:  wsl -u root apt-get update"
    fi

}
