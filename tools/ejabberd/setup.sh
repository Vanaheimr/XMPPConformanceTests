#!/usr/bin/env bash
#
# Sets up an ejabberd far side for the federation run - without root.
#
# Why a second one at all: Prosody alone shows that we can do Prosody. Only a
# second, independently grown implementation tells "right" apart from "happens
# to coincide with one reading". ejabberd is written in Erlang, has a
# different history and different preferences in the handshake - which is
# exactly why it is the interesting second opponent.
#
# Called from within WSL (Debian):
#     bash tools/ejabberd/setup.sh
#
# Afterwards ejabberd serves the domain ejabberd.test on 127.0.0.1:25269 with
# a certificate from a test CA of its own. The test suite finds it over
# JABBER_EJABBERD_CERTS.

set -euo pipefail

PREFIX="${EJABBERD_TEST_PREFIX:-$HOME/ejabberd-test}"
ROOT="$PREFIX/root"
ARCH_DIR="x86_64-linux-gnu"

PEER_DOMAIN="ejabberd.test"

# The same split in two as in the Prosody setup: jabber.test for the outgoing
# run (the address stands at our end by hand, no DNS is needed), localhost for
# the incoming one (so that *ejabberd* can resolve us, without an /etc/hosts
# entry and thereby root being needed).
LOCAL_DOMAIN="jabber.test"
INBOUND_DOMAIN="localhost"

# Both ports lie beside those of the Prosody setup, so that the two far sides
# can run next to each other and no run hangs on the wrong server by accident:
#
#   25269 - here ejabberd listens.       (Prosody: 15269)
#    5270 - here ejabberd dials us       (Prosody falls back to 5269)
#
# The second value is freely choosable only because ejabberd has an express
# switch for it: without an SRV entry it takes outgoing_s2s_port. Prosody
# knows none and stays at 5269.
PEER_S2S_PORT=25269
INBOUND_PORT=5270

# The WebSocket endpoint for the client run (XEP-0198). 5443 is ejabberd's
# default; Prosody lies on 5281, so both can stand next to each other. The
# same listener carries the file uploads of XEP-0363 - one more entry under
# request_handlers, beside /websocket.
WSS_PORT=5443

# Nobody dials this one. ejabberd takes the stanza limits of its WebSocket
# connections from the first ejabberd_c2s listener it finds, and without one
# there are none: from 26.12 on every WebSocket stream then ends in a badarg at
# its first frame, because the XML parser is handed {undefined, undefined} for
# a limit. The nightly's upstream lane found that the day after the release
# (D149).
C2S_PORT=25222

# Three accounts. Two of them because one client needs somebody to talk to:
# without the second there is no checking whether a message handed in during
# the outage comes after the resumption.
#
# The third is a stranger, and the point is that she stays one. alice and bob
# subscribe to each other for the avatar lane, and a roster on a real server
# outlives the test, the suite and the machine - there is no way back from that.
# So every question about what somebody NOT on the roster may see needs an
# account nobody has ever asked for anything. carol is that account: nothing
# subscribes her to anybody, and whatever reaches her, reaches her as a
# stranger.
TEST_USER="alice"
TEST_USER2="bob"
TEST_USER3="carol"
TEST_PASSWORD="geheim"

# Read before the first cd: the helper is found next to this script's folder.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/apt-index-age.sh"

# Every run unpacks into an empty $ROOT from an empty debs/ (D147). Both used
# to be kept, and "for f in *.deb" then unpacked everything that had ever been
# fetched - the upstream package of an earlier JABBER_*_UPSTREAM run included,
# and whichever came last in the glob won. The version line named the package
# this run had chosen, not the one that ended up running: a "Debian" Prosody
# set up after an upstream one said 13.0.1-1+deb13u3 and ran 13.0.8, and a
# "Debian" ejabberd got the upstream launcher and could not start at all.
# What the far side keeps between runs - accounts, archives, certificates -
# lives beside $ROOT, not in it, and stays.
rm -rf "$ROOT" "$PREFIX/debs"
mkdir -p "$PREFIX"/{debs,etc,logs,spool,certs} "$ROOT"

# --------------------------------------------------------------- packages ---
echo "== Fetching and unpacking the packages"
warn_if_the_apt_index_is_old
cd "$PREFIX/debs"

# JABBER_EJABBERD_UPSTREAM (D138) takes ejabberd from ProcessOne instead of
# from Debian. That is what the informational "upstream" lane of nightly.yml
# uses to ask whether a newer ejabberd still behaves the way the measurements
# recorded here say it does - Debian 13 ships 24.12, upstream is more than a
# year past it, and a divergence written down against one says nothing about
# the other.
#
# This is not the one-package swap the Prosody setup gets away with. The two
# builds have nothing in common below the name: Debian spreads ejabberd over
# forty-one packages and the system Erlang, ProcessOne ships one self-contained
# 23 MB bundle under /opt with its own runtime. So the fetching and the path
# surgery fork here - and then join again, because the launcher of the bundle
# honours CONFIG_DIR, LOGS_DIR and SPOOL_DIR exactly as the Debian one does.
if [ -n "${JABBER_EJABBERD_UPSTREAM:-}" ]; then

    # Asked rather than written down: a lane whose question is "does a newer
    # one still fit" has to follow upstream, and a version named in this file
    # would stop following it the day it was typed.
    TAG="$(curl -fsSL https://api.github.com/repos/processone/ejabberd/releases/latest \
           | awk -F'"' '/"tag_name"/{print $4; exit}')"

    if [ -z "$TAG" ]; then
        echo "   ProcessOne named no release - this lane would measure nothing."
        exit 1
    fi

    echo "   1 package (the bundle), ejabberd $TAG"
    wget -q -O "ejabberd-upstream.deb" \
        "https://github.com/processone/ejabberd/releases/download/$TAG/ejabberd_${TAG}-1_amd64.deb"
    dpkg-deb -x "ejabberd-upstream.deb" "$ROOT"

    # No ROOTDIR surgery: this launcher works out where it lies (SCRIPT_DIR)
    # and reaches its own erts from there, so unpacking it under a prefix is
    # all the relocation it needs.
    EJABBERD_CTL="$(ls -d "$ROOT"/opt/ejabberd-*/bin | head -1)/ejabberdctl"

    # The same obstacle as Debian's, quoted differently: without this the
    # launcher breaks off with "can only be run by root or the user ejabberd"
    # before it does anything at all.
    sed -i 's|^INSTALLUSER="ejabberd"|INSTALLUSER=""|' "$EJABBERD_CTL"
    chmod +x "$EJABBERD_CTL"

    # /usr/sbin/ejabberdctl is a two-line shim with /opt written into it, so it
    # is emphatically not the one to put on the PATH.
    EJABBERD_BIN="$(dirname "$EJABBERD_CTL")"
    EJABBERD_LIBS=""
    INETRC_SRC="$ROOT/opt/ejabberd/conf/inetrc"
    EJABBERD_VERSION="$TAG (ProcessOne)"

else

    # ejabberd drags in half the Erlang runtime - forty-one packages. Instead of
    # listing them and maintaining that list at every change of Debian, the set
    # can be worked out by apt itself: --print-uris resolves without installing.
    apt-get install --print-uris -y --no-install-recommends ejabberd 2>/dev/null \
        | grep "^'http" | cut -d"'" -f2 > uris.txt

    echo "   $(wc -l < uris.txt) packages"
    wget -q -N -i uris.txt

    for f in ./*.deb; do dpkg-deb -x "$f" "$ROOT"; done

    # Debian wires ROOTDIR into the Erlang start scripts - and in all three
    # branches of the case distinction, including the one that according to the
    # source is meant to heed ERL_ROOTDIR. Setting that variable therefore looks
    # as if it ought to be enough, and does nothing.
    ERTS_DIR="$(basename "$(ls -d "$ROOT"/usr/lib/erlang/erts-* | head -1)")"

    for f in erl erlc escript dialyzer typer start_erl; do
        [ -f "$ROOT/usr/lib/erlang/bin/$f" ] || continue
        sed -i "s|ROOTDIR=/usr/lib/erlang|ROOTDIR=$ROOT/usr/lib/erlang|g" \
            "$ROOT/usr/lib/erlang/bin/$f"
    done

    # ejabberdctl is the Debian launcher and carries three paths and a user name
    # built in. The user name is the most important intervention: the script
    # breaks off with "can only be run by root or the user ejabberd" before it
    # does anything at all.
    sed -i \
        -e "s|^ERL=\"/usr/bin/erl\"|ERL=\"$ROOT/usr/lib/erlang/bin/erl\"|" \
        -e "s|^EPMD=\"/usr/bin/epmd\"|EPMD=\"$ROOT/usr/lib/erlang/$ERTS_DIR/bin/epmd\"|" \
        -e "s|^INSTALLUSER=ejabberd|INSTALLUSER=|" \
        -e "s|^ERL_LIBS='/usr/lib/$ARCH_DIR'|ERL_LIBS='$ROOT/usr/lib/$ARCH_DIR'|" \
        "$ROOT/usr/sbin/ejabberdctl"
    chmod +x "$ROOT/usr/sbin/ejabberdctl"

    EJABBERD_CTL="$ROOT/usr/sbin/ejabberdctl"
    EJABBERD_BIN="$ROOT/usr/sbin:$ROOT/usr/lib/erlang/bin"
    EJABBERD_LIBS="$ROOT/usr/lib/$ARCH_DIR"
    INETRC_SRC="$ROOT/etc/ejabberd/inetrc"
    EJABBERD_VERSION="$(dpkg-deb -f "$(printf '%s\n' ejabberd_*.deb | head -1)" Version) (Debian)"

fi

# Which ejabberd this actually is, said out loud and into the log. A measured
# divergence is worth exactly as much as the note of which peer it was measured
# against, and that note has to be taken here, where the answer is still known
# (D138).
# Read out of the package and not out of the launcher: ejabberdctl resolves its
# configuration before it will say anything at all, and at this point in the
# script env.sh does not exist yet, so asking it would only produce three lines
# of sed complaining about /opt.
echo "   ejabberd $EJABBERD_VERSION"

# The remaining paths ejabberdctl takes from the environment: it sets its
# defaults with ": ${VAR:=...}", which leaves values already set standing. Both
# launchers do, which is why only the two paths above had to fork.
cat > "$PREFIX/env.sh" <<ENV
export LD_LIBRARY_PATH="${EJABBERD_LIBS:+$EJABBERD_LIBS:}\${LD_LIBRARY_PATH:-}"
export PATH="$EJABBERD_BIN:\${PATH:-}"
export CONFIG_DIR="$PREFIX/etc"
export LOGS_DIR="$PREFIX/logs"
export SPOOL_DIR="$PREFIX/spool"
export ERL_EPMD_ADDRESS="127.0.0.1"
ENV

cp "$INETRC_SRC" "$PREFIX/etc/inetrc"
# ----------------------------------------------------------- certificates ---

echo "== Test CA and certificates"
cd "$PREFIX/certs"

# A CA of its own, not the one from the Prosody setup: that way each far side
# stays buildable by itself, and a run against the one cannot silently live
# off a certificate of the other.
# Existence is not the question, validity is - and this condition used to ask
# only the first. The certificates below are minted with "-days 30", so on day
# 31 ca.crt is still a file, this block is skipped, and the far side comes up
# with an expired chain.
#
# Nothing says so at the time. Prosody and ejabberd both load an expired
# certificate without complaint and report their certificates loaded; the
# failure arrives much later, in a suite that has nothing to do with the clock,
# as "The remote certificate was rejected by the provided
# RemoteCertificateValidationCallback" on every TLS test at once. That is the
# same mistake D105 describes for the inbound probe: a check that asks what is
# convenient to ask rather than what it needs to know, and that agrees with the
# truth right up to the day it does not.
#
# "-checkend 86400" answers "will this still be valid in a day": the margin
# keeps a suite that starts now from expiring halfway through. The leaf
# certificates need no check of their own - they are minted in this same block,
# with the same -days, and signed by this CA, so they stand and fall with it.
if [ ! -f ca.crt ] || ! openssl x509 -in ca.crt -noout -checkend 86400 >/dev/null 2>&1; then

    openssl req -x509 -newkey rsa:2048 -keyout ca.key -out ca.crt -days 30 -nodes \
        -subj "/CN=XMPPConformanceTests ejabberd Test CA" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null

    for d in "$PEER_DOMAIN" "$LOCAL_DOMAIN" "$INBOUND_DOMAIN"; do

        openssl req -newkey rsa:2048 -keyout "$d.key" -out "$d.csr" -nodes \
                -subj "/CN=$d" 2>/dev/null

        # The room service is a domain beside the host, not a corner of it, so
        # it gets a name of its own on the certificate. Our client reaches it
        # through the host and would not notice; ejabberd notices at start-up,
        # and a warning nobody understands is worth one line here.
        if [ "$d" = "$PEER_DOMAIN" ]; then
            SAN="DNS:$d,DNS:conference.$d"
        else
            SAN="DNS:$d"
        fi

        # clientAuth has to go in as well: with SASL EXTERNAL the connecting
        # server presents its certificate as a client certificate.
        cat > "$d.ext" <<EXT
subjectAltName=$SAN
extendedKeyUsage=serverAuth,clientAuth
keyUsage=critical,digitalSignature,keyEncipherment
basicConstraints=CA:FALSE
EXT
        openssl x509 -req -in "$d.csr" -CA ca.crt -CAkey ca.key -CAcreateserial \
                -out "$d.crt" -days 30 -sha256 -extfile "$d.ext" 2>/dev/null

        openssl verify -CAfile ca.crt "$d.crt"

    done

    # Our side loads PKCS#12.
    for d in "$LOCAL_DOMAIN" "$INBOUND_DOMAIN"; do
        openssl pkcs12 -export -out "$d.pfx" -inkey "$d.key" -in "$d.crt" -passout pass:
    done

fi

# ejabberd expects key and certificate in one file.
for f in *.crt *.key; do sed -i 's/\r$//' "$f"; done
cat "$PEER_DOMAIN.key" "$PEER_DOMAIN.crt" > "$PEER_DOMAIN.pem"
chmod 600 ./*.key "$PEER_DOMAIN.pem"

# --------------------------------------------------------- configuration ---

echo "== Configuration"
cat > "$PREFIX/etc/ejabberd.yml" <<CFG
### ejabberd as a far side for the federation run. Generated by
### tools/ejabberd/setup.sh - changes here are lost at the next run.

hosts:
  - "$PEER_DOMAIN"

loglevel: debug
log_rotate_size: infinity

certfiles:
  - "$PREFIX/certs/$PEER_DOMAIN.pem"

ca_file: "$PREFIX/certs/ca.crt"

listen:
  -
    port: $PEER_S2S_PORT
    ip: "127.0.0.1"
    module: ejabberd_s2s_in

  ## Not a way in, but where /websocket below has its stanza limits from - see
  ## C2S_PORT at the top.
  -
    port: $C2S_PORT
    ip: "127.0.0.1"
    module: ejabberd_c2s
    starttls_required: true

  ## The way in for our client: it speaks XMPP over WebSocket (RFC 7395), not
  ## over the raw 5222 stream. Without this handler there would be no way in
  ## for it.
  -
    port: $WSS_PORT
    ip: "127.0.0.1"
    module: ejabberd_http
    tls: true
    request_handlers:
      /websocket: ejabberd_http_ws

      ## XEP-0363. The upload service is addressed over XMPP and serves its
      ## files over HTTP, and here both ends meet on one port: the slot is
      ## asked for through /websocket, the file arrives through /upload.
      /upload: mod_http_upload

## "required", not "required_trusted": both demand STARTTLS, but only the
## second demands a valid chain on top of it and would thereby rule dialback
## out. This way our side decides which method comes into play - if we present
## a client certificate, ejabberd offers EXTERNAL; if we present none,
## dialback is left.
s2s_use_starttls: required
s2s_access: all
s2s_dns_timeout: 5

## Without an SRV entry ejabberd dials this port. Prosody knows no such switch
## and falls back firmly on 5269 - which is why our incoming listener can
## stand on a port of its own here, and both far sides can run next to each
## other.
outgoing_s2s_port: $INBOUND_PORT

acl:
  local:
    user_regexp: ""

access_rules:
  local:
    allow: local

modules:
  mod_disco: {}
  mod_ping: {}
  mod_roster: {}
  mod_version: {}

  ## XEP-0220: without this module ejabberd refuses every connection that
  ## cannot identify itself over a certificate.
  mod_s2s_dialback: {}

  ## XEP-0288: allows both directions over one connection. Without the module
  ## ejabberd answers an incoming stanza exclusively over an *own* outgoing
  ## connection - that is how RFC 6120 section 4.1 sees the stream, and how
  ## every full-grown server behaves.
  mod_s2s_bidi: {}

  ## XEP-0198 together with resumption. resume_timeout short enough for a test
  ## to wait out the expiry, long enough for a reconnect.
  mod_stream_mgmt:
    resume_timeout: 60
    max_resume_timeout: 300

  ## XEP-0045. The rooms live on a component of their own, which is a domain
  ## beside the host and not a corner of it.
  ##
  ## access_create has to be said: by default ejabberd lets only local users
  ## create rooms, and "local" is an access rule, not a fact about the account.
  ## A test that cannot create a room can check nothing about entering one.
  mod_muc:
    host: "conference.@HOST@"
    access_create: all
    access_persistent: all
    access_mam: all

    ## XEP-0359, and it is not decoration here. A reply into a room may not
    ## point at the id of the stanza (XEP-0461, section 4) - everybody present
    ## sees a different one - so it points at the name the room itself gave the
    ## message. Prosody attaches one only for a room that archives; whether
    ## ejabberd does the same is exactly what the room lane is there to find
    ## out, and it cannot find out anything about a room where archiving was
    ## never switched on.
    default_room_options:
      mam: true

  ## The archive the rooms above write into.
  ## XEP-0363. The service lives on a component of its own, upload.@HOST@,
  ## which ejabberd announces under disco#items - the way a client is meant to
  ## find it.
  mod_http_upload:

    ## Both URLs have to be written out. The default is
    ## "https://@HOST@:5443/upload", and @HOST@ becomes ejabberd.test - a name
    ## nothing here can resolve, because this setup needs no root and writes
    ## no /etc/hosts. What the service puts into the slot is what the client
    ## dials, so it has to say 127.0.0.1.
    put_url: "https://127.0.0.1:$WSS_PORT/upload"
    get_url: "https://127.0.0.1:$WSS_PORT/upload"

    docroot: "$PREFIX/upload"

    ## The same small limit as on the Prosody side, and for the same reason:
    ## a refusal has to be provokable without moving ten megabytes through the
    ## loopback. That the two services agree on the number is convenient and
    ## nothing more - each announces its own in the disco form, and the client
    ## has to read it rather than know it.
    max_size: 1048576

  ## XEP-0163 (and XEP-0084 on top of it). ejabberd carries personal eventing
  ## inside mod_pubsub rather than as a module of its own, and the "pep" plugin
  ## has to stand among the plugins for a client to be able to publish into a
  ## node of its own at all.
  ##
  ## "flat" beside it because it is what a plain pubsub service uses, and
  ## leaving it out would trade one missing thing for another.
  ## And mod_caps, which mod_pubsub refuses to start without - ejabberd
  ## says so outright, which is the friendly way to find out. The
  ## dependency is the mechanism itself: a server decides whom to push a
  ## PEP node to by reading the caps in their presence, so a pubsub
  ## service without somewhere to keep caps has nobody to push to.
  mod_caps: {}

  mod_pubsub:
    plugins:
      - flat
      - pep

  mod_mam:
    default: always

  ## XEP-0160: keeps what is sent to somebody who is away and hands it over on
  ## their next presence. Prosody loads its counterpart unasked; without this
  ## one ejabberd answers <service-unavailable/> and keeps nothing.
  mod_offline: {}

  ## Commands for ejabberdctl and nothing a client can see. "send_stanza" is
  ## the one this set-up needs, further down.
  mod_admin_extra: {}
CFG

# ------------------------------------------------------------------ start ---

echo "== Start"
# shellcheck disable=SC1091
. "$PREFIX/env.sh"

"$EJABBERD_CTL" stop >/dev/null 2>&1 || true

# Wait until the node is really gone: "stop" returns at once, the shutdown is
# still running. A "start" that comes too early then fails with "node is
# already running" - and with "set -e" that ends this script.
#
# "status" alone is not "gone" (D147). It answers through an RPC, and that
# fails as soon as the node stops taking calls - while its beam.smp is still
# running and its name still sits in epmd. "start" checks exactly those two
# (check_start in ejabberdctl: the name in "epmd -names" and pgrep on the
# node), so a loop that only waited for "status" let it through early: one
# setup in three, run back to back, ended with exit 4. So the loop waits for
# the process too - this ejabberd's own, the one under $ROOT - and a node that
# will not go in 30 seconds is ended the way Prosody's setup ends its
# predecessor.
for _ in $(seq 30); do
    if ! "$EJABBERD_CTL" status >/dev/null 2>&1 \
       && ! pgrep -f "$ROOT/.*beam.smp" >/dev/null; then
        break
    fi
    sleep 1
done
pkill -f "$ROOT/.*beam.smp" 2>/dev/null || true

# The spool is ejabberd's Mnesia database, and Mnesia does not go backwards
# (D147): a spool that ejabberd 26.09 wrote in an upstream run stops 24.12 from
# Debian at the first table it creates ("ejabberd_auth_mnesia, passwd"), and
# the start fails. Nothing in it is needed across a change of version - the
# accounts are registered again below on every run - so it is kept while the
# version stays and emptied when it changes - here, once the old node is down,
# because a node that is shutting down still writes its log into the spool. A
# spool from before this note was taken has no note and is emptied once.
if [ "$(cat "$PREFIX/spool/.written-by" 2>/dev/null || true)" != "$EJABBERD_VERSION" ]; then
    rm -rf "$PREFIX/spool"
    mkdir -p "$PREFIX/spool"
    printf '%s\n' "$EJABBERD_VERSION" > "$PREFIX/spool/.written-by"
fi

rm -f "$PREFIX/logs/ejabberd.log"

"$EJABBERD_CTL" start

# Not "ejabberdctl started": that waiting runs over a second Erlang node,
# which on the first attempt finds no name in the epmd yet and then does not
# wait but breaks off hard - "Runtime terminating during boot". Waiting from
# the outside gets by without that second node.
started=0
for _ in $(seq 30); do
    if "$EJABBERD_CTL" status 2>/dev/null | grep -q "is running"; then
        started=1
        break
    fi
    sleep 1
done

if [ "$started" = 1 ]; then

    echo "   ejabberd is running."

    # The accounts only now: ejabberdctl register goes over an RPC call into
    # the running node, unlike Prosody's prosodyctl, which touches the files
    # directly. With the server stopped there would only be a "nodedown" here.
    for u in "$TEST_USER" "$TEST_USER2" "$TEST_USER3"; do
        "$EJABBERD_CTL" register "$u" "$PEER_DOMAIN" "$TEST_PASSWORD" 2>&1 \
            | grep -iv "^$" | head -1 || true
    done

    # The OMEMO devices of earlier runs, and their bundles (D166). The reason is
    # the one in tools/prosody/setup.sh: every OMEMO test signs in as a new
    # device, the lists only ever grow, and a client asks for the bundle of
    # every device it encrypts to. alice had 196 here and bob 138.
    #
    # Not by removing files. Prosody keeps a directory for each node, ejabberd
    # one table for all of them, avatars included. So the owner deletes the two
    # nodes, the way XEP-0060, section 8.4, has it. On a fresh server there is
    # nothing to delete, and the error that comes back goes to nobody.
    for u in "$TEST_USER" "$TEST_USER2" "$TEST_USER3"; do
        for node in devices bundles; do
            "$EJABBERD_CTL" send_stanza "$u@$PEER_DOMAIN" "$u@$PEER_DOMAIN" \
                "<iq type='set' id='setup-$node'><pubsub xmlns='http://jabber.org/protocol/pubsub#owner'><delete node='urn:xmpp:omemo:2:$node'/></pubsub></iq>" \
                >/dev/null || true
        done
    done

    # "send_stanza" says that it was sent and not what came of it. So the table
    # is asked, and asked again: the stanza is handled at a moment of its own.
    removed=0
    for _ in $(seq 10); do
        rm -f "$PREFIX/logs/nodes.txt"
        "$EJABBERD_CTL" dump_table "$PREFIX/logs/nodes.txt" pubsub_node >/dev/null 2>&1 || true
        if [ -s "$PREFIX/logs/nodes.txt" ] && ! grep -q "urn:xmpp:omemo:2:" "$PREFIX/logs/nodes.txt"; then
            removed=1
            break
        fi
        sleep 1
    done
    rm -f "$PREFIX/logs/nodes.txt"

    [ "$removed" = 1 ] \
        && echo "   OMEMO devices of earlier runs removed." \
        || echo "   WARNING - OMEMO devices of earlier runs are still there; the OMEMO rounds get slow."

    grep -q "Start accepting TLS connections at 127.0.0.1:$WSS_PORT" "$PREFIX/logs/ejabberd.log" \
        && echo "   WebSocket endpoint on $WSS_PORT." \
        || echo "   WARNING - no WebSocket endpoint on $WSS_PORT; the XEP-0198 run falls away."

else
    echo "   ERROR - ejabberd has not come up:"
    tail -30 "$PREFIX/logs/ejabberd.log" 2>/dev/null
    exit 1
fi

cat <<DONE

Done. ejabberd serves $PEER_DOMAIN on 127.0.0.1:$PEER_S2S_PORT (S2S) and
wss://127.0.0.1:$WSS_PORT/websocket (client), accounts
$TEST_USER@$PEER_DOMAIN, $TEST_USER2@$PEER_DOMAIN and $TEST_USER3@$PEER_DOMAIN,
password $TEST_PASSWORD. The third one is a stranger to the other two and is
meant to stay one - see the note beside the names in this script.

Outgoing run, from Windows:

    \$env:JABBER_EJABBERD_CERTS = '\\\\wsl.localhost\\Debian$PREFIX/certs'
    dotnet test XMPPConformanceTests\\XMPPConformanceTests.csproj --filter FullyQualifiedName~EjabberdFederationTests

Incoming run - that one has to run *in* WSL, because ejabberd does not reach
us otherwise: the Hyper-V firewall discards every connection from WSL to the
Windows host. Inside WSL everything is loopback:

    JABBER_EJABBERD_CERTS=$PREFIX/certs \\
    dotnet test /mnt/c/.../XMPPConformanceTests/XMPPConformanceTests.csproj \\
        --artifacts-path /tmp/conformance-artifacts \\
        --filter FullyQualifiedName~EjabberdFederationTests

Log:   $PREFIX/logs/ejabberd.log
Stop:  CONFIG_DIR=$PREFIX/etc LOGS_DIR=$PREFIX/logs SPOOL_DIR=$PREFIX/spool \\
       $EJABBERD_CTL stop
DONE
