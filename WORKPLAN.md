# Work plan

What is open on the client and the server, in what order that makes sense and
why. The detailed description of the individual gaps stands in
[README.md](README.md) — here stands only what is to be **done**.

State: 2026-08-15

---

## Done

| What | Evidence |
|-----|-------|
| Split into one class per file, uniform namespace, licence header | `e42c684` |
| `XMPPClient` as a real client class, `Program.cs` nothing but console UI | `e42c684` |
| `ILogger` instead of `Console.WriteLine` in the library | `e42c684` |
| Send lock, CTS leak, roster push check, close handshake timeout | `e42c684` |
| `Jabber.Tests` with `XMPPServer` as the far side, multi-client scenarios | `e42c684` |
| SCRAM and caps test vectors from RFC 5802/7677 and XEP-0115 | `e42c684` |
| SCRAM `ExtractValue` anchored, caps sorting octet by octet | `78fdb1c` |
| XEP-0198 counts correctly (both directions, nonzas, overflow) | `78fdb1c` |
| `XMPPServer` into the main project, "fake" out of the type names | `78fdb1c` |
| `#region Usings` in every file | `78fdb1c` |
| RFC 6120 §8.2.3: unanswered IQs get `<service-unavailable/>` | `87f3dd6` |
| RFC 6120 §8.3/§4.9: stanza and stream errors are evaluated | `0249de1` |
| Stanza frames and roster over `XElement` instead of regex | `15a11aa` |
| `message` and `presence` payloads over `XElement` (XEP-0085/0115/0184/0280/0333) | `107aa87` |
| `iq` payloads over `XElement` (XEP-0030/0060/0199); raw text parameters gone | `39cb6fb` |
| Setup phase untangled: IQ correlation instead of discarding, negotiation over `XElement` | `cc9dccb` |
| S3: presence only to subscribers, presence probe, state on login | `4fe23cd` |
| S3c: sign-off at the end of the connection, on a break as well | `fdb8c3b` |
| S3b: subscription handshake, a roster set leaves the subscription alone | `590d38c` |
| The client evaluates `subscribed`/`unsubscribed`/`unsubscribe` instead of reading them as presence | `a5bc49d` |
| Resource settable, a `<conflict/>` leads to a second bind without a wish | `2f6f830` |
| One test spent six minutes in twenty reconnects | `4a2b3b6` |
| S1: transport on Hermod's WebSocket server, the server speaks `wss://` | `a92583e`, `b97db5e`, `2ebc805` |
| S2: credentials derived instead of in the clear, SCRAM on the server, account store | `d54dacb`, `c35ae85`, `d29dc3c` |
| A sign-off was remembered as the last presence and handed in later — cause of the sporadic failure | `bccf648` |
| S4: domain branch, error path, federation of two servers (without a real transport) | `d9c4333`, `323795f` |
| S4b-1: S2S protocol layer without a transport (`S2SStream`) | `f0a4bbd` |
| S4b-2: WebSocket S2S over real sockets together with TLS | `8e0aec3` |
| S4b-3: dialback (XEP-0220) against the vector of the XEP, the domain shown instead of claimed | `c92560d`, `a60631c` |
| S4b-4: framing exchangeable, XML splitter, TCP with `jabber:server` streams | `a24d1f2`, `e0d88f4` |
| S4b-6: STARTTLS (RFC 6120 §5.4) together with downgrade protection | `f4a9c80` |
| S4b-7: SASL EXTERNAL (XEP-0178) over the TLS certificate | `031f8ca` |
| S4b-8: SRV resolution (RFC 6120 §3.2, RFC 2782) | `0d1391f` |
| S5: cross-domain subscriptions (RFC 6121 §3) | `a94b416` |
| S6: subscription pre-approval (RFC 6121 §3.4) | *(this commit)* |

Every one of these corrections is secured by mutation testing: the fix turned
back, checked that exactly the responsible tests fail, the fix put in again.
Current state of the suite: **709 tests, 0 failures** in a good three minutes,
and since the switch of the default it runs with XEP-0198 negotiated. Skipped
is what has nothing to check without a foreign far side — six federation tests
that can run only inside WSL — as well as one that checks a property which
exists only in STARTTLS operation.
Six named exceptions, where a mutation stays green: the two lines in the
WebSocket connection teardown (see S4b-2), the comparison in
`DialbackKey.Verify` over `FixedTimeEquals` (a timing side channel is not
observable functionally), the slot identity in the connection cache
(see S4b-3), the moment of the SASL pinning (see D1), the shortcut over the
empty offline store (see D14) and the resetting of
`_lastConnectError` (see D31). There were six: the question of origin
before the `<sent>` carbons in the offline branch (D15) survived only because
its throw vanished in the `catch` while a frame was being processed — since D18
it is reported, and six tests strike the mutation down.

---

## The server is to become a real server

`XMPPServer` came about as a far side for tests. It is to lose the image of a
mere test server — for that three things were missing, the first of them is
done now, and a fourth would be the proof that it works. The complete list of
gaps stands in
[README.md](README.md#what-the-server-lacks-for-production-use).

### S1. TLS ✅

Done. The server speaks `wss://` with a self-signed certificate, as RFC 6120 §5
demands it; the whole suite runs over it. Implemented in four steps: `a92583e`
(reference to Hermod), `b97db5e` (transport), `2ebc805` (TLS), plus `4a2b3b6`
as a find along the way.

The transport is delivered by Hermod's `AWebSocketServer` — `HttpListener` and
the hand-written receiving loop are gone. `XMPPServer` does not inherit it but
holds a private derivation that overrides `ProcessTextMessage`; that way its
public surface stays small and all the tests went on compiling unchanged.

What lay differently than expected during the rebuild:

- Not one name collision but two: besides `WebSocket` also `IPAddress`. Both
  aliases have to stand **inside** the namespace declaration — at the level of
  the compilation unit the namespace member wins.
- Receiving does not run over `OnTextMessageReceived` but over the overridden
  method `ProcessTextMessage`; the event belongs to the example class
  `WebSocketMirrorServer`, not to the base class.
- The constructor parameter is called `TCPPort`, not `HTTPPort`.
- Close, ping and subprotocol negotiation were **no** problem — the suite was
  green on the first full run. The only real deviation: Hermod always answers a
  close frame and offers no switch against it. `CompleteCloseHandshake = false`
  therefore delays the answer instead of suppressing it.

**What stayed open about it:**

- No STARTTLS (RFC 6120 §5.4), and TLS is not enforced — whoever builds the
  server with `useTLS: false` still gets `ws://`.
- The certificate is self-signed and created at runtime. For operation there
  would have to be a way to deposit one of one's own.
- The original side effect is still outstanding: the server still offers PLAIN
  alone, so the SCRAM path of the client is as before tested only against the
  RFC vectors.

### S2. Permanent account management ✅

Done in three steps: `d54dacb` (credentials), `c35ae85` (SCRAM on the server),
`d29dc3c` (account store).

Passwords no longer lie in the clear but as what RFC 5802 §3 provides for:
salt, iteration count and per mechanism `StoredKey` and `ServerKey`.
`IXMPPAccountStore` carries accounts and rosters; `InMemoryAccountStore`
remains the default, `FileAccountStore` writes a JSON file.

**The side effect from S1 is thereby redeemed:** the server offers
SCRAM-SHA-256, SCRAM-SHA-1 and PLAIN, and because the client takes the
strongest by itself, the whole suite runs over SCRAM-SHA-256. The SCRAM path of
the client is thereby checked integratively for the first time — its check of
the server signature in particular, for which there was no test before that
would have noticed its failure.

**What stayed open about it:**

- **No channel binding** (`SCRAM-SHA-*-PLUS`). The GS2 header is checked for
  agreement, and RFC 5802 §6 demands no more than that of a server without
  channel binding either.
- ~~**An unknown account is refused before the exchange begins.** With that the
  server betrays whether an account exists; RFC 5802 §7 recommends carrying on
  with a made-up salt.~~ ✅ done in D50 — and the source given was wrong: §7 of
  RFC 5802 is the formal syntax, and the RFC recommends nothing about this. The
  recommendation stands in RFC 6120 §13.11.
- **The account file is unencrypted** and its access rights are not set. The
  keys stored are no passwords, but they do allow a login to be checked.
- **No creating of accounts over XMPP** (XEP-0077 In-Band Registration) and no
  password change.
- The iteration count stands at 4096, the lower bound from RFC 7677 §4. Too
  little for operation; settable per account.

### S3. Presence only to subscribers ✅

Done. Undirected presence now goes only to contacts with `from` or `both` and
to our own further resources; to that come presence probes and the handing in
of the contact state on login.

### S3b. Subscription handshake (RFC 6121 §3) ✅

Done. The four steps change the rosters of both sides and set off roster
pushes; `ask='subscribe'` holds a pending request fast. After the acceptance
the current presence goes to the applicant at once (§3.1.5), after a withdrawal
an `unavailable` (§3.2.2). A roster set no longer touches the subscription
state (§2.3).

What stayed open about it:
- ~~Pre-approval (§3.4) is missing~~ ✅ done in S6.
- ~~A request to an account that is not connected at the time is not kept
  (§3.1.3)~~ ✅ done in S7.

### S3c. `unavailable` at the end of the connection ✅

Done. When a session ends — orderly, broken off or at an exception — the server
signs the resource off with the same recipients that got its sign-on. If the
client has signed off itself, the repetition is left out.

### S4. Two servers, two clients, one message ✅ (routing) / ⚠️ (transport)

The target picture stands: two `XMPPServer` instances with different domains, a
real `XMPPClient` at each, and a message goes from one to the other — together
with the answer back and together with presence. Done in two steps: `d9c4333`
(domain branch and error path), `323795f` (federation).

**Decided:** routing and addressing first, the transport later. `IServerLinks`
is the place where it is put in; `DirectServerLinks` connects two servers in
the same process.

What came along with it: a stanza to a foreign domain used to vanish without a
trace. Now a `<remote-server-not-found/>` comes back (RFC 6120 §10.4.3, the
condition from §8.3.3).

**What stays open — and the reason why this is no ✅ on its own:**

- **There is no real transport.** `DirectServerLinks` has no stream, no TLS, no
  dialback and no authentication: the domain a far side may speak for is simply
  claimed. For operation that is nothing.
- **No dialback (XEP-0220) and no SASL EXTERNAL.** The sender check on the way
  in is there and sharp — it is exactly what a real transport builds on
  afterwards — but there is nothing that shows the claim of the far side to be
  true.
- ~~Cross-domain subscriptions are missing~~ ✅ **done (S5).** The handshake now
  runs across the border as well.
- ~~No resolution over DNS~~ — done in S4b-8.

### S4b. The real S2S transport

**Decided: both.** Not the one *or* the other — TCP for the federation with
existing servers, WebSocket for routes between two instances of this server.

| | TCP 5269 | WebSocket |
|---|---|---|
| Framing | one open `<stream:stream>`, stanzas as child elements | one frame = one stanza |
| TLS | STARTTLS **in** the stream (RFC 6120 §5.4) | TLS under the handshake, before it |
| Finding | DNS SRV `_xmpp-server._tcp` (RFC 6120 §3.2) | no standard, configuration by hand |
| Far sides | ejabberd, Prosody, everything | only another instance of this server |

**S4b-1 ✅ The protocol layer, without a transport under it.** `S2SStream` (new,
`Jabber/Server/S2SStream.cs`) knows neither socket nor WebSocket frame: it gets
incoming frames handed to it as strings and sends outgoing ones out over a
function. Both roles (`Initiate`/`Accept`) master the `<open/>` handshake under
RFC 7395 §3.4, the stream ID given out by the recipient (the anchor for
dialback), stanza in and out, `<close/>` and stream errors.
The stream is directed (RFC 6120 §4.1) — an outgoing stream takes no stanzas,
that would be XEP-0288 and negotiated, not assumed.

`ReceiveFromRemoteAsync` has got a twin, `AcceptFromRemoteAsync`, that says as a
`RemoteStanzaResult` *why* something was refused. That was necessary because the
refusals now weigh differently: a `from` the far side may not speak for ends the
stream with `<invalid-from/>` (RFC 6120 §8.1.1.1); a recipient on a third domain
costs only the one stanza. `DirectServerLinks` did not know this difference — it
could only discard, never end the stream.

**S4b-2 ✅ WebSocket transport.** `WebSocketServerLinks` (new,
`Jabber/Server/WebSocketServerLinks.cs`) is `IServerLinks` over a real socket:
incoming a branch of its own on `AWebSocketServer` on a second port with the
subprotocol `xmpp-server`, outgoing `ClientWebSocket` with a connection cache per
domain. `WebSocketServerLinks.Connect(a, b)` wires up like
`DirectServerLinks.Connect`, only with real addresses and a pinned certificate
instead of a mere object reference. `WebSocketFederationTests` drives the same
target picture as `FederationTests`, this time over real sockets together with
TLS.

A stream error now ends the WebSocket connection as well, not only the XMPP
stream (RFC 6120 §4.9 demands exactly that) — otherwise a connection would stay
open on which nothing happens any more on the protocol side. Honestly noted:
this part and the symmetric exit of the receiving loop mesh with each other in
the current test setup (the one side closes actively, the other reacts to the
regular WebSocket close as it is), so that a mutation test which turns back only
one of the two places does not point reliably at exactly this line. Both stay,
because RFC 6120 §4.9 demands the teardown of the connection independently of
whichever other mechanism — only the test sharpness for it is still missing.

**What WebSocket S2S can do now and what it cannot:** connect, TLS, a stanza
there and back, a sender check with a consequence (stream *and* connection end),
and since S4b-3 a shown far-side domain. What is still missing: the resolution
over SRV instead of over a configuration list, the behaviour when two servers
dial each other at the same time (double connections), and which transport is
chosen when a domain would be reachable over both. SASL EXTERNAL has been there
since S4b-7, but only on the TCP route — over WebSocket dialback stays the only
way.

**S4b-3 ✅ Dialback (XEP-0220).** The domain of the far side is now shown instead
of believed. `DialbackKey` computes the key under XEP-0220 §2.1.1 (procedure from
XEP-0185), checked against the published vector — `SHA256(Secret)` goes into the
HMAC as a **hex string**, not as raw bytes, and the order is the target before
the sender domain. Both other readings yield a coherent but wrong key.

`S2SStream` masters all three roles: the server building up identifies itself
unasked with `<db:result/>`, the accepting one has the key checked and answers
`valid`/`invalid`, the authoritative one recomputes a foreign `<db:verify/>`.
Before a passed dialback the stream carries no stanza — that is the line which
makes the exchange a safeguard in the first place (XEP-0220 §1).

**Where the value sits:** `WebSocketServerLinks.VerifyDialbackKeyAsync` does not
ask the one that is just now identifying itself, but the address *this* server
has deposited for the sender domain — over a short-lived connection of its own.
Whoever falsely gives themselves out as `left.example` is therefore never asked
themselves; asked is the real `left.example`, and it does not know the key. In
place of the DNS resolution of the XEP steps the far-side list of the operator.
For the purpose that is rather stricter than DNS (which is unauthenticated), but
it does not fill itself: a domain without a deposited address cannot be checked
and is therefore refused.

Two errors came to light while doing this, both older than this step:

- **Hermod's `WebSocketServerConnection` compares itself over `LocalSocket`** —
  and that is the same one for a listener for every accepted connection. An
  ordinary `Dictionary` thereby holds *all* incoming connections to be one and
  the same: the second got the stream of the first together with its sending
  function on a socket long since closed. `XMPPServer` has always got out of the
  way of that with `ReferenceEquals`; the S2S entrance does it now as well.
- **The connection cache cleared up only when the setup had already been
  finished successfully.** Did the stream die while still being set up — with
  dialback the normal case, because the setup takes several round trips —, the
  entry stayed for ever. Now it is cleared up over the identity of the slot.

**S4b-4 ✅ TCP as a second framing.** `TcpServerLinks` speaks `jabber:server`
streams over TCP (RFC 6120) — the same protocol layer, under it
`TcpStreamFraming` instead of `WebSocketFraming` and `XmlStreamSplitter` instead
of finished frames. `TcpFederationTests` checks the same as the WebSocket version
and runs green.

**The answer to the question from S4b-1: no, `S2SStream` did not stay
unchanged.** In six places RFC 7395 sat fast in the code — the two `<open/>`
sendings, the `<close/>`, the two recognitions for those, and, most
inconspicuously, an `XElement.Parse` on the stream header. Over TCP the header is
an *open* tag; every TCP connection would have failed with `<bad-format/>`.
The abstraction had taken on the shape of its first implementation, exactly as
noted here as a risk. What has held is all the rest: handshake, stream ID,
dialback, sender check, error handling, life cycle — and that is now shown
instead of claimed, because `S2SStreamTests` drives the same class with both
framings, without a socket.

Confirmed along the way: the decision from S4b-3 to read dialback elements over a
regular expression instead of over an XML parser pays off here. A `<db:result/>`
over TCP is not well-formed taken by itself — its prefix hangs on the root
element.

A find that only a measurement delivers: the first delivery took 4167 ms instead
of 82 ms. Not TLS, but `localhost` — the name resolves to IPv6 first, the
listener binds the IPv4 loopback, and each of the two connections (stanza stream
and dialback query) paid about two seconds of fallback. Everything worked, only
slowly; no test would ever have gone red.

**What stays open about S4b-4:**

- ~~No STARTTLS~~ ✅ **done.** `TcpTlsMode` chooses between plain text, TLS from
  the first byte on and STARTTLS under RFC 6120 §5.4; the default is STARTTLS.
  The negotiation stands in the transport and not in `S2SStream` — the stream
  before TLS is a throwaway stream whose state is discarded after the encryption
  (§5.4.3.3), and so the protocol layer gets no opportunity at all to carry
  anything over out of it. `TcpFederationTests` has run twice since then, once
  per mode of operation.
- ~~**No run against ejabberd or Prosody.**~~ ✅ made up for in S8 — and the gap
  was bigger than supposed, see there.
- **No SRV resolution**, far sides are entered by hand.

**S4b-7 ✅ SASL EXTERNAL (XEP-0178).** The domain of the far side is shown over
its TLS certificate instead of over a query back.
`TcpServerLinks.UseSaslExternal` asks for a client certificate for that;
`CertificateIdentity` says which domains it holds for. The difference is
measurable from outside and is checked that way too: with SASL EXTERNAL
`DialbackVerificationCount` stays at zero, without it it rises. The number of
connections is no use for that — other things run over the border as well, among
them the automatic receipt of the client, and it is on exactly that that the
first version of this test failed.

Deliberately strict: is there a SAN extension, then the common name no longer
counts (RFC 6125 §6.4.4) — otherwise a certificate with a fitting CN and harmless
SANs would suffice. Wildcards do not hold. After a `<failure/>` there is no
falling back to dialback: whoever wanted to identify themselves by certificate
and was refused has a problem that a weaker procedure covers up instead of
solving.

What came out while doing this: the stream restart after a successful SASL
(RFC 6120 §6.4.6) needs **two** things, and both were missing at first. The XML
splitter has to be reset, otherwise it holds the second `<stream:stream>` to be a
child element of the first and waits for ever for its closing tag — the
connection would stand still without anything looking broken. And "identified"
alone does not suffice as a starting signal: for a moment the stream is
identified and nevertheless not open, and whoever sends there loses the stanza
silently. For that there is now `WaitUntilReadyAsync`.

**What stays open about S4b-7:**

- **`id-on-xmppAddr` is not read** (OID 1.3.6.1.5.5.7.8.5), although XEP-0178
  names it as the intended form. It sits as an `otherName` in the SAN, and the
  library enumerates dNSName and IP addresses alone. A far side that identifies
  itself *only* over that is refused, although it is in the right.
- **Only on the TCP route.** Over WebSocket dialback stays the only way.
- **The chain is not checked against a CA.** `CertificateIdentity` says *what
  for* a certificate is issued, not whether it is to be trusted — that is decided
  by the deposited check in the TLS handshake, in the test setup a pinned
  fingerprint.

**S4b-8 ✅ SRV resolution (RFC 6120 §3.2.1).** Far sides no longer have to be
entered by hand. `DnsS2SAddressResolver` asks `_xmpp-server._tcp.<domain>` and
falls back without an entry to the domain itself; `SrvSelection` brings the
targets into the order from RFC 2782. An entry by hand still goes first - a
decision of the operator weighs heavier than a piece of information out of the
network.

The part critical to the selection is the weighting: it is **no** sorting by
weight, but a weighted draw without replacement. Whoever sorts descending instead
sends all traffic to the strongest machine, and the load spreading never takes
place - that would be noticed only in operation, and even there only by someone
who looks at the utilisation. The source of randomness is therefore settable, so
that the course of events stays checkable.

**Checked against a real DNS server**, not against a rebuilt answer: Hermod
brings one along, `InMemoryDNSZone` takes the entries, and the query runs over
real DNS packets. That paid off at once - `DnsFederationTests` wires up two
servers quite without a list and uncovered in doing so that the **dialback query
back** did not use the resolver at all. It looked only into the far-side list;
with a rebuilt resolver that would never have been noticed, because no test would
have got by without a list.

**What that means for the root of trust, and it is a worsening:** until now there
stood in the dialback check the list of the operator alone, and it drew its
sharpness from exactly that. Is the authoritative address looked up over DNS,
then dialback is only as reliable as the resolution - that is how XEP-0220 is
meant, but it is less than before. Whoever does not want that leaves
`AddressResolver` null and enters their far sides.

Unchanged it holds: **the certificate is checked against the domain sought**, not
against the machine name from the SRV entry (RFC 6120 §13.7.2.1). Otherwise an
attacker who can forge DNS would bring the yardstick along with them. For that
there is a test of its own, and the mutation for it is caught.

**What stays open about S4b-8:**

- **No `_xmpps-server._tcp`** (XEP-0368, direct TLS without STARTTLS). The
  choice between the two services would be a decision of its own.
- **No DNSSEC.** Without that the resolution stays unattested; it says where a
  connection goes, never with whom.

**Two things that must not go under while doing this:**

- **The weaker way sets the level.** Both transports have to show the domain of
  the far side equally well. `S2SStream` can still be built without dialback
  (`RequiresDialback == false`) — that is meant for `DirectServerLinks` and for a
  later SASL EXTERNAL way, not as a shortcut. The WebSocket transport switches it
  off nowhere.
- **Dialback sticks to the stream.** XEP-0220 is defined over XML streams and
  hangs on the stream ID. Over WebSocket there is no `<stream:stream>`, but
  `<open/>` with `id` (RFC 7395 §3.4) — `S2SStream.StreamId` carries it.
  That works, but is a determination of our own that nobody besides us knows;
  whether TCP carries the same layer unchanged is decided in S4b-4.

---

### S5. Cross-domain subscriptions ✅

The handshake from RFC 6121 §3 assumed that the same server has both rosters in
hand: the outgoing way tended both halves, the incoming one none at all.
A subscription presence from outside was only handed through to the client - it
arrived, but the server forgot it, and the answer found no entry before it that
it could have changed.

Now each side tends exactly **one** half, namely its own, and the agreement
arises solely out of both laying out the same sequence of stanzas differently:
the one sets `from`, the other `to`. To guess the other half would be wrong —
over the border one learns of one another only what is expressly sent.

Implemented are the four transitions (§3.1.6, §3.2.3, §3.3.3) and the
self-answering from §3.1.4: may the applicant see the contact anyway already,
then that one's server answers itself instead of asking the user again. Without
that an applicant whose roster got lost would never come right again without
bothering the contact.

Besides that `RouteToAsync` now addresses outgoing stanzas centrally. Inside a
server it knows itself whom it distributes to; over the border the `to` is all
the far side has.

**What stays open:**

- ~~A request to an account that is not connected at the time is not kept
  (§3.1.3)~~ ✅ done in S7 — and for both cases in the same place.
- The central addressing in `RouteToAsync` is held fast by no test; see the note
  in the code.

### S6. Subscription pre-approval ✅

RFC 6121 §3.4: to let a contact in before they ask. The section distinguishes
four cases, and all of them hang on the same question — is there a request or
not. The same `<presence type='subscribed'/>` is once an agreement and once a
pre-approval; the stanza looks the same in both cases, the difference sits solely
in the roster of the sender.

For that the server first had to learn to note down open requests. `RosterEntry`
got `PendingIn` beside `Ask` — the two directions of the same question: the one
holds fast that *we* have asked, the other that *there was an asking*. Without
both, §3.4 could not be implemented at all. To that comes `Approved`, which
appears as `approved='true'` in the roster result and push. (`PendingIn` has
vanished again in S7; the fact has lain wholly elsewhere since then.)

The half that is easy to overlook: at a pre-approval the `subscribed` may
**not** go out (cases 3 and 4). Did it go out all the same, the contact would get
an agreement to a question they never put, and their server would build a
subscription out of it that their user knows nothing about. The other way round a
pre-approved request may not be delivered to the user in the first place — the
server answers for them.

The incoming `subscribe` now runs for local and foreign origin through the same
place. The decision does not hang on where the request came from, but solely on
the roster of the recipient; to take it twice would mean creating two
opportunities to take it differently.

**The client has got a half of its own.** `AcceptSubscriptionAsync` breaks off
without an open request and puts a counter-request — both are wrong for a
pre-approval. `PreApproveContactAsync` does neither the one nor the other and
refuses of its own accord when the server has not announced the feature (§3.4.1
demands exactly that).

**What stayed open:** a request to an account not connected at the time was
still not kept (§3.1.3) — done in S7.

### S7. Kept subscription requests ✅

RFC 6121 §3.1.3, rule 4: whoever is not connected at the time is to get their
requests all the same. Up to here they were lost without replacement, and
unnoticed on both sides at that — the applicant saw `ask='subscribe'` in their
roster and waited for an answer, the contact had never learned that they were
asked.

**Kept is always, not only when nobody is there at the time.** The rule demands
the delivery to *every* resource the contact still creates afterwards, until they
agree or refuse. To keep a request only when by chance nobody was connected
missed exactly the frequent case: signed on, but just not looking, then signed
off. With that the distinction of cases falls away too — there is no offline
branch, but one way.

**`RosterEntry.PendingIn` is gone again.** The state from S6 was a yes/no for the
same fact that now lies wholly in `XMPPAccount.PendingSubscriptionRequests`: the
kept request *is* the open request. Two places for one fact run apart sooner or
later; §3.4.2 has asked the same place since then that §3.1.3 fills. The asking
and the settling are one step in doing so (`ForgetSubscriptionRequest` delivers
whether something was there), so that they cannot be separated.

**And the roster stays clean.** The security warning of the same section forbids
a roster entry for an applicant that has not yet been agreed to — until now one
arose, with `subscription='none'`. Whoever can write arbitrary strangers into
foreign rosters can fill them up.

**The stanza is stamped instead of built anew.** `HandleSubscriptionAsync` used
to put together a fresh `<presence …/>` and thereby threw the `<status/>` away —
the reason with which a human decides about the agreement. Rule 4 demands
however the *complete* stanza, "including any extended content contained
therein"; without this change the appeal to it would have been wrong.

**Two limits, both out of the section itself.** Per sender exactly one request
stays standing, and the first at that — otherwise whoever asks last would
determine what the contact gets to see, and could exchange it as often as they
liked (appendix A, table 6 says about it: do not deliver again). To that
`MaxStoredSubscriptionRequests` per account, default 100: the security warning
expressly advises an upper bound, because what strangers send is kept. Is it
reached, then the new request is discarded instead of a kept one being displaced
— the other way round the real request of an acquaintance could be pushed out on
purpose.

**Incidental find:** `FileAccountStore` did not write `Approved` along at all
since S6 — a pre-approval survived no restart. Now both persist, pre-approval and
kept request; "kept" would mean "until the next restart" otherwise.

14 mutations, 11 dead at once. The three survivors were instructive:

- *Handing in later at every presence instead of at the *becoming* available*: no
  test saw the difference. In operation every change to "away" would have put the
  same unanswered request up again. Held fast by
  `AStatusChange_DoesNotRepeatTheRequest`.
- *A repeated request displaces the kept one*: invisible, because the only test
  for it had signed the contact off — then refusing and replacing look the same.
  With a connected contact every accepted request goes out at once, and the
  difference becomes visible.
  `AFurtherRequest_IsNotDeliveredAgain` now checks both, number and content.
- *`AutoApproveAsync` does not forget the request*: survived, and rightly so —
  the only caller decides for the automatic agreement before it keeps anything,
  and both ways to `from` clear the request away anyway. The line is a statement
  about the order in `DeliverSubscribeAsync`, not about this method; it stands
  with exactly this note in the code.

**What stays open:** the upper bound throws away silently — neither the applicant
nor the contact learns of it. That is the answer the section recommends to the
danger of exhaustion, but it stays a loss without a receipt.

### S8. Run against Prosody ⚠️ — a find that concerns the federation

Since S4b there stood here: *every single procedure is checked against our own
far side, none against a foreign one.* The run is made up for, against Prosody
13.0.1.

**The setup stands in `tools/prosody/setup.sh` and needs no root.** The package
can be fetched with `apt-get download` and unpacked into a prefix with
`dpkg-deb -x`; Prosody brings finished binary modules along, nothing is compiled.
Four paths built fast into the Debian launcher are bent round, to that `LUA_PATH`,
`LUA_CPATH` and `LD_LIBRARY_PATH`. Two traps along the way, both without a usable
error message: `libicu76` does not stand in the dependencies but is needed by
`util.encodings.so`; and Prosody's `certmanager` discards PEM files with CRLF
wordlessly as *"non-certificate (based on contents)"*.

**What carried straight away.** STARTTLS under RFC 6120 §5.4, TLS 1.3, our
CA-signed certificate as a client certificate, `EXTERNAL` offered by Prosody and
accepted — in the log: *"Accepting SASL EXTERNAL identity from jabber.test"*,
*"Incoming s2s connection jabber.test->prosody.test complete"*. Our stanza
arrived and was processed. The whole way out is right.

**For that the server first had to be able to accept a certificate from
outside.** It always built itself a self-signed one. No foreign far side can
check that: it would have to know exactly this one, and it arises anew at every
start. `XMPPServer` now takes one in — not for the test, but because every
operation outside this test suite needs it.

**And then the find.** Prosody answers the ping — the answer stands in the log —
and does **not** send it back over the stream the question came over. It builds
a connection of *its own* to `jabber.test` for that, fails at it and discards the
answer:

```
Received[s2sin]: <iq from='alice@jabber.test/...' to='prosody.test' type='get'>
mod_s2s  debug  opening a new outgoing connection for this stanza
s2sout   debug  s2s connection attempt failed: unable to resolve service
s2sout   debug  Not eligible for bouncing, discarding <iq ... type='result' ...>
```

Exactly so is RFC 6120 §4.1 meant: an XML stream is **one-sided**, and an S2S
connection carries only one direction.

> **Correction (S9).** Here there stood at first that our federation answers over
> the same stream and thereby does it wrong. That is demonstrably not so.
> `TcpServerLinks.DeliverAsync` and `WebSocketServerLinks.DeliverAsync` go
> without exception over `GetOrCreateOutboundAsync`, and
> `S2SStream.ProcessStanzaAsync` expressly refuses a stanza on an outgoing stream
> — with exactly this section as the reason in the comment. Our side therefore
> behaves like Prosody.
>
> What the run really showed: Prosody could not get at `jabber.test`. In WSL
> there is no DNS for `.test`, and the Hyper-V firewall discards the way from WSL
> to the Windows host anyway. Both sides behaved correctly, the environment did
> not allow the way back.
>
> The run has thereby shown the **outgoing** way against a foreign far side and
> left the **incoming** one open — not because of an error, but because the far
> side had no way back. The error sat in my reading of the log, not in the code.

**What really follows from it — two ways, both work steps of their own:**

- **XEP-0288 (Bidirectional Server-to-Server Streams).** Both directions over one
  connection, negotiated over `urn:xmpp:features:bidi`. Prosody announces it as
  soon as `mod_s2s_bidi` runs — the setup switches it on, and the announcement is
  checked. No fixing of an error, but the extension that makes the way back
  needless: exactly what is missing here. Done in S9.
- **Check incoming connections against a foreign far side**, that is, let Prosody
  dial us. The way without the extension. The code for it stands, checked it is
  only against our own far side.

**What additionally blocks the second way here:** WSL2 runs in NAT mode, and the
Hyper-V firewall discards connections from WSL to the Windows host. Windows → WSL
goes, the counter-direction does not. That hits dialback as well, whose query
back needs exactly this direction — this is why the setup runs over SASL EXTERNAL
with a shared test CA and not over XEP-0220. To change that would go over
`networkingMode=mirrored` in `.wslconfig` or a firewall rule; both are a decision
about the machine, not about this project.

**Test suite.** `ProsodyFederationTests` skips itself without a setup, so that the
ordinary run stays untouched. `TheStreamToProsodyCarriesAStanza` passes against
the real far side. `APingReachesProsodyAndComesBack` is shut down instead of
deleted — it holds fast that without XEP-0288 no answer comes as long as the far
side cannot reach us.

### S9. XEP-0288 — both directions over one connection ✅

The extension that makes the way back needless. The initiator sends after TLS a
`<bidi xmlns='urn:xmpp:bidi'/>` as soon as the far side announces
`urn:xmpp:features:bidi`; after that the same connection carries both
directions.

**Both roles, not only the one.** Offered on incoming connections, asked for on
outgoing ones — `UseBidirectionalStreams` switches both at once.
Only half the extension would help only half the federation.

**The two safeguards from section 4, and both are no formalities:**

- *"MUST NOT send stanzas to the peer before it has authenticated"* — whoever has
  not shown who they are gets nothing. Without this line foreign post could be
  fetched with a mere claim in the stream header: build a connection, call
  yourself `example.com`, ask for the counter-direction, wait.
- *"MUST only send stanzas for which it has been authenticated … the value of
  the stream's 'to' attribute"* — over the counter-direction only our own domain
  goes out. The same check we impose on the far side holds here for us.

To that, to refuse an unannounced `<bidi/>`: otherwise a counter-direction could
be forced that this server never offered.

**The order uncovered something.** The `<bidi/>` has to go out before SASL *and*
before dialback. Our initiator however sent the unasked `<db:result/>` from
XEP-0220 already at the stream header — that is, before the features were there
at all out of which the bidi offer can be read. It now waits for the features in
both cases. `BidiAlsoGoesOutBeforeDialback` found that at the first run.

**Checked against Prosody.** `APingOverABidirectionalStream` passes against the
real far side, and its log shows exactly the expected:

```
Received[s2sin_unauthed]: <bidi xmlns='urn:xmpp:bidi'>
debug   Requested bidirectional stream
Received[s2sin]:  <iq ... type='get' id='ping-1'>
Sending[s2sin]:   <iq from='prosody.test' ... type='result'>
```

`Sending[s2sin]` instead of `opening a new outgoing connection` — the answer
takes the existing connection. With that the **incoming** way of our protocol
layer is shown against a foreign far side for the first time as well, if over the
counter-direction and not over a real incoming connection.

**The setup of the tests is deliberately one-sided.** `left` knows `right`,
`right` does not know `left`. The usual `TcpServerLinks.Connect` is no use for
that — it enters both sides, and then the answer would arrive over a connection
of its own without bidi ever having been involved. This is why the test checks
`BidirectionalDeliveryCount` and not only the arrival, and this is why there is
`WithoutBidi_TheAnswerIsLost` as a counter-check.

Incidentally: in this setup dialback is no use as proof, for its query back would
go in of all directions the one that does not exist. SASL EXTERNAL gets by
without a way back — the same consideration as at the Prosody setup.

11 mutations, 9 dead at once. The two survivors:

- *Selection without a domain comparison*: invisible, because only one far side
  hung on every test. In operation it would be a leak between two foreign
  servers — the stanza would go to the wrong far side, which does discard it, but
  has read it beforehand, and the actual recipient would get nothing without an
  error running up anywhere. Held fast by `TheReturnPath_GoesToTheRightDomain`
  with three servers.
- *Switch in the transport*: survived rightly. `BidiEnabled` is set only when the
  stream was created with `offerBidi`, and that comes from the same switch — the
  line is a shortcut, no safeguard. It stands with this note in the code.

**What stayed open:** WebSocket S2S did not negotiate bidi — made up for in S9b.

### S9b. XEP-0288 over WebSocket as well ✅

The same extension on the second transport. In operation it weighs less there,
because at both ends hang instances of this server that have entered each other.
To have it all the same is the answer to the point that two transports under the
same protocol layer should not behave differently: what holds for the one should
not first have to be looked up at the other.

**The rule of selection now lies at one place.**
`S2SStream.TryDeliverOverBidiAsync` — the comparison of the domain is exactly the
rule at which a mutation got past at the mutation run in S9, and two versions of
it would have been two opportunities for the same error. Since then tests of
**both** transports kill the same mutation.

**The setup cannot repeat the sharp probe from S9, and that is admitted.** Over
TCP the far side does not know us, and without a counter-direction the answer is
lost — the force of proof hangs on that there. Over WebSocket that does not go:
this way identifies itself exclusively over dialback (SASL EXTERNAL does not
exist here), and its query back needs exactly the direction that would then not
exist. Both sides are therefore entered here, the answer would arrive without
bidi as well, and this is why these tests check `BidirectionalDeliveryCount`
instead of the arrival. The fixture comment says that, so that the difference
does not look like carelessness.

**One test of mine was plainly wrong.** I had assumed the dialling server uses no
counter-direction — it has no incoming connection after all. The counter stood at
3 however. As soon as even one stanza runs back, even a receipt under XEP-0184,
the far side dials for its part, and then the first side has an incoming
connection too, which it prefers from then on. Two servers that know each other
therefore fall together under bidi onto the connections they have anyway. That is
the purpose of the extension — but nothing on which an assurance independent of
time could be based. The test is replaced, the observation stands as a comment at
the remaining one.

5 mutations, all dead.

### P4. Prosody dials us ✅

The incoming way against a foreign far side — the last direction that was
checked only against our own. What stood before a real server here for the first
time: our stream header as the answering one, our feature announcement, our
acceptance of a foreign `<auth mechanism='EXTERNAL'/>` and the identity check out
of the certificate laid before us. The way back from S9 did run in the incoming
direction, but over a stream *we* had built.

Prosody's log says it exactly:

```
prosody.test:saslauth  Initiating SASL EXTERNAL with localhost
prosody.test:saslauth  SASL EXTERNAL with localhost succeeded
s2sout   Outgoing s2s connection prosody.test->localhost complete
s2sout   Sending[s2sout]: <iq to='alice@localhost/...' type='result' from='prosody.test'>
```

**No intervention in the firewall.** The blocker was the whole time that the
Hyper-V firewall (`DefaultInboundAction = Block` on the WSL vSwitch) discards
every connection from WSL to the Windows host. To set a rule for that would be a
change to the security settings of the machine. It goes without as well: in WSL
there lies a .NET 10 SDK, so the test runs **there**, in the same network as
Prosody — all loopback, no firewall in between.

    JABBER_PROSODY_CERTS=~/prosody-test/certs \
    dotnet test /mnt/c/.../Jabber.Tests/Jabber.Tests.csproj \
        --artifacts-path /tmp/jabber-artifacts \
        --filter FullyQualifiedName~ProsodyFederationTests

The `--artifacts-path` holds the Linux build artefacts out of the Windows tree;
without it the two runs write over each other's `obj` directories.

**Two names for our side, and the difference is the core.** So that Prosody can
dial us, it has to resolve our domain. An entry in `/etc/hosts` would need root;
`localhost` stands there anyway. The test server therefore serves this domain in
the incoming case and listens on 5269 — the port Prosody falls back to without an
SRV entry. Prosody moves aside to 15269 for that and binds 127.0.0.1 alone. For
the outgoing case it stays at `jabber.test`, where the address stands by hand and
no DNS is necessary.

**Expressly without XEP-0288.** With bidi the answer would come over the existing
stream, and the incoming way would be unchecked again. The test holds that fast
with two side conditions: `InboundConnectionCount > 0` and
`BidirectionalDeliveryCount == 0`. Without them it would pass even if the answer
had taken a quite different way.

**No mutations for this step** — there is no new production code. P4 changes only
the setup and the test suite; its yield is that existing code has stood before a
foreign far side for the first time. `APingReachesProsodyAndComesBack` has fallen
away: the shut-down test said nothing any more that the two running ones do not
say.

### P5. Dialback against Prosody ✅ — and an error the run brought out

XEP-0220 was lastly the only procedure that was checked against our own far side
alone. A ping round trip exercises both roles at once, because each direction
builds a connection of its own and each building side has to identify itself: we
dial and send `<db:result/>`, Prosody asks at the authoritative server of our
domain — that is us again. Then Prosody dials to deliver the answer, sends
`<db:result/>` for its part, and we ask at `prosody.test`. Both roles, one test.

Which procedure comes into play is decided in doing so by **our** side: do we lay
a client certificate before them, then Prosody offers `EXTERNAL`; do we lay none
before them, then only dialback is left. `UseSaslExternal` is the whole
difference between the two tests, and `DialbackVerificationCount` separates them
cleanly — in the EXTERNAL case it has to be zero, in the dialback case greater
than zero. Without these two assurances every test would pass in the respective
other regime as well.

**A Prosody switch that silently does nothing.** At first there stood here a
second VirtualHost with `s2s_secure_auth = false`. It looked right and had no
effect: `mod_s2s` is a **global** module and reads the switch *once* on loading
(`mod_s2s.lua`, line 40). Set per VirtualHost it goes nowhere. Prosody went on
refusing us with `<not-authorized/>` — "Your server's certificate could not be
validated". The intended way is the exception list `s2s_insecure_domains`, and
that is in now; the second VirtualHost is gone again, because a configuration
line without an effect is worse than none.

**And then the actual find: `TcpServerLinks.DisposeAsync` left accepted
connections open.** It cancelled the token, ended the listener and cleared away
the *outgoing* streams — the incoming ones not. Cancelling the token does not
suffice for that: the reading on a socket does not break off reliably with it,
the loop stays standing until the far side hangs up.

It became visible in that Prosody went on answering the next request for thirty
seconds over the long since dead socket — the test server was gone, the
connection from Prosody's point of view not. Between two instances of this server
that never comes out, because there both sides disappear at the same time. In
operation it means: whoever ends the server leaves every far side in the belief
that it can go on delivering, and everything delivered is lost.

Held fast by `DisposingTheLinks_ClosesEstablishedInboundConnections` — without
TLS, because it is about the socket and not about the handshake over it. The
mutation that takes the `Dispose` of the connection out again dies at exactly
this test.

Incidentally the same omission came out in the fixture: the teardown did not
clear `_links` away, and the port 5269 held fast was missing for the next test. A
failed bind looks like a protocol error in doing so — that cost two test runs.

### P6. Run against ejabberd ✅ — the second witness, and what it alone saw

Prosody alone shows that we can manage with Prosody. Where our understanding of
the protocol deviates from the norm, but Prosody joins in the same deviation,
that does not come out. Therefore a second, independently arisen server:
ejabberd 24.12, in Erlang, a different background, a different circle of authors.

Setup in `tools/ejabberd/setup.sh`, after the same pattern as Prosody: unpacked
without root, a test CA of its own, `ejabberd.test` on 127.0.0.1:25269. Two
places wanted a different tool than at Prosody:

- **Erlang is wired fast to `/usr/lib/erlang` in Debian** — and that in all three
  branches of the case distinction in the `erl` start script, even in the one
  that according to the source is supposed to heed `ERL_ROOTDIR`. To set the
  variable looks as though it would have to suffice, and does nothing. The same
  trap as Prosody's `CFG_*`, only better camouflaged.
- **`ejabberdctl` breaks off with "can only be run by root or the user ejabberd"**
  before it does anything at all. Empty `INSTALLUSER`, then it goes.

The four tests mirror the Prosody suite; the common mechanics are pulled into
`AForeignPeerFederationTests`, so that each suite carries only domain, ports,
environment variable and its own prose. ejabberd listens on 25269 and dials us on
5270 (`outgoing_s2s_port`) — both far sides can thereby run beside each other.

**The find: we overlooked ejabberd's bidi offer.** XEP-0288 gives out two
namespaces and means two things by them — `urn:xmpp:features:bidi` for the
announcement, `urn:xmpp:bidi` for the element with which the building server
accepts it. Prosody keeps to that. ejabberd 24.12 puts the *enabling* element
into the features, that is, it announces `<bidi xmlns='urn:xmpp:bidi'/>`.

We saw no offer in that, sent no `<bidi/>`, and the answer to the ping went over
a connection that did not exist: thirty seconds of timeout, no error, no message.
Exactly the sort of failure XEP-0288 is meant against.

Before a change came out of it, three findings instead of suppositions:

1. The XEP (1.0.1, 2016) names for the announcement unambiguously
   `urn:xmpp:features:bidi`.
2. ejabberd's own codec maps **both** forms onto separate types — asked directly:
   `urn:xmpp:features:bidi` → `{s2s_bidi_feature}`, `urn:xmpp:bidi` →
   `{s2s_bidi}`.
3. Its *building* side looks for `{s2s_bidi_feature}`, is therefore conformant
   and understands our announcement. Upstream the accepting side has been fixed
   in the meantime (`s2s_in_features(Acc, _) -> [#s2s_bidi_feature{}|Acc].`).

Out of that follows a one-sided change: `S2SStream.AnnouncesBidi` reads both
forms, announced is still only the one of the XEP. Lenient in reading, strict in
writing — and no line more than that, because for a second announcement no
evidence lay before us.

**And a test that would have been right twice and once not.** The bidi ping
passed, then failed and passed again. The log said what it was down to: ejabberd
had the bidi stream, but chose a *cached* `s2s_out` to `jabber.test` for the
answer, created in an earlier run and pointing at a long since dead ephemeral
port.

Where that came from: our `<message>` to the bare domain `ejabberd.test` has no
recipient there and is refused — and for the refusal ejabberd creates an outgoing
connection to us that survives the test. An `<iq type='result'/>` may under
RFC 6120, section 8.3.1, never be answered and therefore leaves nothing behind.
After that three times in a row 8/8 without a restart in between.

Two things stick to that. First: the Prosody suite sends the same message and has
not come out so far — it was not changed all the same, because for that no
evidence lies before us and a change without evidence is only noise. Second: that
ejabberd prefers an old `s2s_out` to an existing bidi stream is a second
peculiarity; it bites only because our test server lies on a different port at
every run.

**What stayed open** was whether ejabberd really accepts our announcement when
*it* dials us — here only concluded from its source. Observed in the meantime,
and the conclusion was **wrong**: see R6.

---

## Client

### XEP-0198 against a real server ✅ — and the client could not log in at all

The counting was right against `XMPPServer`, that is, against our own
understanding of what a stanza is. The run against Prosody was to check that. It
did not get that far at first.

**The client could log in at no RFC 7395 conformant server.** Prosody refused the
bind IQ with `<unsupported-stanza-type/>` and closed the stream. In the log stood
why: it arrived as `<iq … xmlns=''>`.

RFC 7395, section 3.3.3 demands that every frame is readable for itself as a
complete XML document, "complete with all relevant namespace and language
declarations". Over TCP the content namespace stands once at the
`<stream:stream>` and holds for everything in it; over WebSocket there is no such
enclosing element, and a stanza without a declaration of its own stands in *no*
namespace. Our server never found fault with it, because it recognises stanzas by
the local name and does not look at the namespace at all — both sides made the
same error, so it did not come out.

Fixed in `StanzaNamespace.Apply`, called in `XMPPConnection.SendAsync` — the same
one place through which the counting also happens, and for the same reason: it is
the only one through which every outgoing frame runs.

**And the fix brought a second error out.** All at once
`APingOverABidirectionalStream` failed: our server handed the `jabber:client`
stanza on unchanged onto the S2S stream, and there it is no valid stanza —
Prosody answered with an error IQ. As long as the stanza carried no namespace at
all, it inherited the right one silently on the S2S stream; the error was there
the whole time and invisible. It would have hit every real client whose stanza
goes over the domain border.

Fixed in `RouteToAsync`, beside `StampTo` — the one switch between "here" and
"elsewhere".

Seven mutations, all struck down by exactly the responsible tests: the client
does not stamp (four Prosody tests), the server does not exchange
(`APingOverABidirectionalStream`), the check of the name gone (twelve tests right
across the counting), a naive "an xmlns stands somewhere" (the bind IQ case), a
prefix declaration counts as the default namespace, a `>` in the attribute value
ends the start tag, `LastAcknowledged` reports our own counter.

**The actual result:** the counting is right.
`ProsodyCountsTheSetupExactlyAsWeDo` compares after the complete setup — carbons,
roster, first presence, and nonzas in between — our `OutboundCount` with
Prosody's `h`, and both values are equal. Checked is equality and not only an
emptied queue: too big an `h` would clear it as well, and a client that counts
too little would get through with that. That is what `LastAcknowledged` is there
for in the first place.

**The counter-direction at the domain border** stayed open here at first and is
done in the meantime — see below.

### Switch of the default ✅ — and a test that stopped checking without saying so

`StreamManagementEnabled` stands at `true`. The reason for the switched-off
default — a counting that was faulty once — has been gone since the Prosody run.

**The switch alone would have effected nothing at all.** `AXMPPTests.CreateClient`
set it hard to `false` and thereby overwrote the default; the whole suite would
have gone on running without XEP-0198, and the changeover would have gone through
unchecked. The parameter is therefore now `Boolean?`: `null` means "leave the
default standing". Only with that does the suite run with what a caller without an
opinion of their own gets.

Two tests hung on that, and the second is the more instructive:

- `Disconnect_StopsKeepalive` went **red**. The keepalive loop chooses its means
  by the situation: with XEP-0198 it sends an `<r/>`, otherwise an XEP-0199 ping.
  The test counted pings, and those came no more.
- `Reconnect_DoesNotAccumulateKeepaliveLoops` stayed **green**. It checks an upper
  bound, and "zero pings are at most seven pings" holds true. The test stopped
  measuring and said nothing about it.

Both now run over both procedures (`[TestCase(true/false)]`) and count what the
loop actually sends. And the upper bound has a lower bound facing it — without it
the test would pass even when no keepalive fires at all, and that is exactly what
it was for a while.

The default itself now has a test (`StreamManagement_IsNegotiatedByDefault`) that
checks both: the value and that it comes through as far as the wire. A test on
the property alone would pass even if the setup ignored it afterwards.

Three mutations, all struck down by exactly the responsible tests: the default
back to `false`, the keepalive sends nothing any more under XEP-0198 (kills both
keepalive tests in the SM case — the second only because of the new lower bound),
and `CreateClient` nails the switch fast again.

---

## Stream resumption (XEP-0198 section 5)

Two cuts, because the `<resume/>` itself sits in the setup phase of the client —
after the login, **before** the resource binding. Without a client that sends it,
no test way leads there: the test base drives real `XMPPClient` instances, and
those always bind. A second, hand-written SASL client only for this one test
would be effort without insight, for R2 follows immediately.

### R1. The server keeps broken-off streams ✅

The part that is checkable without a returner.

**The identifier was guessable, and nobody noticed.** The earlier version sent
`id='sm-{connection number}'` — a small number anybody reading along can count
along with. Without a resumption it was without consequence: there was nothing
that could be taken over with it. With it it would have become a way in, for the
identifier is the only secret that identifies a returner. Now it comes out of the
random generator, 128 bits.

**The actual intervention sits where until now the sign-off happened
unconditionally.** Does the connection break, then the server has always created
a sign-off in the name of the client (RFC 6121, section 4.5.2) — otherwise the
contacts carry the resource as online for ever. Whoever may come back may not do
that: the contacts would see a disappearing that would have to be taken back
straight after, and between the two presences would lie everything that went to a
supposedly signed-off resource in the meantime.

So the stream is parked instead of signed off — and that demands the
counter-check at once: **a postponed sign-off that never comes is worse than one
that is too early.** Nobody would notice it. Therefore a pass at the beat of a
second which clears away expired streams and makes up for the sign-off, and a
test that waits for exactly that.

A trap in doing so that became visible only while writing: the clearer calls the
same `AnnounceUnavailableAsync` that parks at the front. Without a preceding
`EndResumption()` it sees a resumable stream again and parks it anew — with a new
deadline, for ever. The mutation that removes this line kills the expiry test.

To that the buffer of the not yet acknowledged stanzas, out of which a resending
would have to happen after a resumption. It is filled only at a promised
resumption — otherwise it would be a store nobody ever reads from — and empties
itself at the `<a h='…'/>` of the client, in the same modulo arithmetic as on the
client side.

Five mutations, each struck down by exactly the responsible test: never park,
expiry without `EndResumption`, promise unasked, identifier out of the connection
number, buffer does not empty itself.

### R2. The client comes back ✅

The attempt sits exactly between login and binding. Does it succeed, then there
is no new resource — and no second presence, no second roster fetch, no renewed
negotiation: a resumed session is no new one.

**The manager has to survive the reconnect.** `InitialiseManagers()` created it
anew at every setup; on it however hang the identifier and the unacknowledged
stanzas. It is now the only one that stays standing — its session state it resets
itself as soon as an `<enabled/>` comes.

**The identifier is no proof of identity, but a selection.** It travels over the
wire; whoever intercepts it would otherwise have a foreign session together with
the full JID and the roster, without ever having seen a password. The stream on
which the `<resume/>` arrives has to be logged in to **the same account** already
— identified itself the client has beforehand, over SASL.
`AStolenId_DoesNotHandOverTheStream` holds that fast.

**Three things only the run showed:**

1. *A clean `<close/>` may not be parked.* Five existing tests failed, and they
   were right: the server held every proper sign-off to be a disturbance, kept it
   for a minute and kept quiet about it to the contacts that long. XEP-0198
   section 5.3 holds for broken-off streams, not for ones taken leave of.

2. *A parked stream has to stay deliverable to.* `SessionsOf` filtered on open
   connections — what arrived during the disturbance was discarded instead of
   going into the buffer. Without this change the resumption saved only what was
   on its way in the last tenth of a second before the break, and the actual case
   — connection gone, messages come all the same — would fail.

3. *`<enable/>` and `<enabled/>` belong under the same lock.* Does a stanza go
   out in between, then the server counts it and the client does not — that one
   resets its counter only at the `<enabled/>`. The states then stay exactly one
   apart, and the buffer never runs empty again.

And the counter-check to the resending: the `h` in the `<resumed/>` clears the
queue of the client away as far as the state of the server. Without that every
recipient would get everything the server had long since twice after every break.

Six mutations, all struck down by exactly the responsible tests: the check of the
account gone, the manager anew at every setup, a parked stream takes nothing in,
a clean taking of leave is parked, the client never resumes, and after the
resumption the full setup runs all the same.

**Two test errors of my own on the way**, both of the same sort — an assurance
that demands more than the test means:

- The waiting condition `IsConnected && ResumableStreamCount == 0` was already
  fulfilled while the client still stood in the middle of the setup. The mutation
  "manager anew at every setup" got past that, because the assurances read the
  old manager before it was replaced. Now it is waited for the *finished* setup.
- `AcknowledgedStanzas_LeaveTheBuffer` demanded an **empty** buffer while Bob's
  XEP-0184 receipts went on putting entries in. Wrong in about every third full
  run, run on its own never. Meant was: what was acknowledged does not lie in
  there any more.

**Not covered** stayed here at first a stanza the client sends off successfully
and that never reaches the server — done in the meantime, see R7.

### R3. Resumption against Prosody ✅

Up to here the resumption was checked only against our own server — both sides
with the same understanding of when a `<resume/>` may be sent, what belongs in it
and what comes back. Prosody does not have this understanding from us.

Necessary for that were two things: a **break from our side** (`KillConnection()`,
the counterpart to `XMPPSession.Kill()` — against a foreign far side the session
cannot be cut from over there, and a proper signing off is exactly the opposite of
what is to be checked) and a **second account** on Prosody, otherwise there is no
sender for a message during the disturbance.

It ran straight away, and because that was suspiciously smooth, into the Prosody
log first instead of believing it. There stands the whole course of events:
`Session going into hibernation (not being destroyed)`, our
`<resume previd='…' h='2'/>`, `mod_smacks resuming existing session`,
`<resumed previd='…' h='3'/>` and `resending all unacked stanzas that are still
queued after resume`.

**Two mutations, two tests too weak — and both times the same cause:** the
assurance was fulfilled without a resumption as well.

- *"Never resume"* let `ProsodyHoldsBackWhatArrivedDuringTheOutage` pass. Prosody
  delivers the message even when the client binds a new resource — it just goes
  there then. That it arrives shows nothing about the resumption. Now it is
  additionally checked that it was the same stream.
- *"Leave out resume='true'"* let both new tests pass. Without a promise the
  identifier is `null` on both sides, and `null == null` means "unchanged". Both
  now check first that anything was promised at all.

The comparison "before equals after" is only then a piece of evidence when
something stood there *before*. That is the third test in this session that was
green and measured nothing.

### R4. The same probe against ejabberd ✅ — and this time no find

ejabberd gets an `ejabberd_http_ws` handler on 5443, `mod_stream_mgmt` and two
accounts. The seven checks are pulled into `AForeignPeerStreamManagementTests` —
they check the same for every far side, and what differs the derivations lay down
in twenty lines. A third server thereby costs almost nothing.

**Fourteen out of fourteen, no deviation.** That is a different result than at
XEP-0288, where ejabberd sent the enabling element instead of the announcement in
the stream features and we therefore overlooked its offer. At XEP-0198 both
servers agree in everything we check: counting of the setup, nonzas, our counter
of what comes in, promise, resumption, resending.

That is no wasted run. Before it was open whether our resumption hangs on
Prosody's reading; now it is not that. A second witness that confirms says less
than one that contradicts — but it says something.

Two differences in the setup, both banal and both would have become a trap on
wiring them fast:

- The WebSocket path is called `/websocket` at ejabberd, `/xmpp-websocket` at
  Prosody. RFC 7395 prescribes none.
- `ejabberdctl register` goes over an RPC call into the running node and needs it
  started; `prosodyctl register` touches the files directly and wants it
  *stopped*. Exactly the wrong way round.

### R5. The namespace in the counter-direction ✅ — and it was missing everywhere

Noted was a narrow thing: what comes in from a foreign server stands in
`jabber:server` and is handed on unchanged to the local client. The second test
for it has shown that it lies broader — **the server has never sent its clients a
namespace at all.** Bind answer, carbons confirmation, roster, presence:
everything without.

That is the same error as the one Prosody refused at the bind IQ of the client,
only mirror-inverted. Over WebSocket there is no enclosing `<stream:stream>` from
which a stanza could inherit its namespace (RFC 7395, section 3.3.3); over the
domain border it changes from `jabber:server` to `jabber:client` (RFC 6120,
section 4.8.1).

Neither ever came out, and for the same reason: our client recognises stanzas by
the local name and does not look at the namespace at all. This leniency has
covered up the error on the client side for years and here once again. A foreign
client would presumably be stricter — and we would learn of it from them first.

Fixed in `XMPPSession.SendAsync`: the one place through which every frame to a
client runs, and chosen for the same reason as at the counting. Nonzas stay
outside; `<enabled/>` goes past this place anyway, but is no stanza either.

Two mutations, both struck down by exactly the two new tests: set no namespace at
all, and `jabber:server` instead of `jabber:client`.

The run against Prosody and ejabberd stayed green unchanged afterwards — the
change concerns only what our clients get from our server.

### R6. Offering and asking separated ✅ — and the conclusion from P6 falls

`UseBidirectionalStreams` steered both at once: the announcement on incoming
connections and the request on outgoing ones. That was not merely unsharp — it
made the one direction **unobservable**. As long as our outgoing connection uses
the counter-direction, the far side answers over that and does not dial us in the
first place; there was therefore no state in which our announcement could show
itself.

Now two switches, `OfferBidirectionalStreams` and `RequestBidirectionalStreams`.
With that there is the state "offer, do not ask", and with that the test
`ThePeerTakesTheReturnPathWeOffered`: two pings, because at the first the incoming
connection does not exist yet, and `BidirectionalDeliveryCount` as evidence.

**Prosody accepts, ejabberd 24.12 does not.** Exactly the deviation the second
server is there for — and it refutes what stood here in P6. There I had concluded
from ejabberd's *master* that its building side looks for the XEP form
`urn:xmpp:features:bidi`, and out of that, that our announcement suffices. The
shipped 24.12 behaves differently: it announces `urn:xmpp:bidi` itself and
apparently looks for the same.

The same error as back then in the small: concluded from the source of one version
to the behaviour of the running one. The difference is that this time it came out,
because a test asked after it.

Fixed by **two** announcements. On the wire it stays unambiguous: the enabling
element is called `urn:xmpp:bidi` in both readings, so only one answer comes back,
and whoever knows only the XEP form passes over the second element as an unknown
feature. After the change both servers accept the counter-direction.

Incidentally a third thing hung on the same switch: whether we *use* an existing
counter-direction at all. That belongs to the offering and not to the asking — and
is now quite without a switch, because `BidiEnabled` presupposes both already.

Two mutations, both struck down by `ThePeerTakesTheReturnPathWeOffered`: announce
only the XEP form (ejabberd falls out), and hang the offering on the switch for
the outgoing side again (both fall out).

### R7. The lost stanza ✅ — a case that did not exist in the process

`ResendUnackedAsync` had been implemented since R2 and unchecked, and the reason
was no omission but a problem of the setup: there was no way to create a stanza
that leaves the wire successfully and nevertheless does not arrive. A broken-off
socket lets the sending fail at once and loudly, and a stanza not sent is not
counted along in the first place — the queue therefore always stayed empty, and
the whole branch never ran.

`XMPPServer.SwallowClientStanzas` produces the case: the server takes the frame in
and throws it away **before** it records, counts or hands it on. To the client it
looks like a successful sending, to the server as if nothing had ever come. Nonzas
stay untouched — without them neither `<r/>` nor `<resume/>` would be possible in
this state, and the case would be unreachable again.

The switch falls in with the existing switches for error cases
(`CompleteCloseHandshake`, `RouteStanzas`, `AnswerAckRequests`,
`BroadcastPresence`) and is the same thought: some ways are walkable only when
the server misbehaves on purpose.

Two mutations, both struck down by
`StanzasLostInFlight_GoOutAgainAfterResumption`: resend nothing at all, and count
along again while resending. The second is the one that stayed expressly
unstruck in R2 — there it stood noted that no test way exists for it. Now there
is one.

With that the whole XEP-0198 strand has no unchecked line any more.

### D1. The SASL downgrade ✅ — never weaker than the last time

The client took the strongest mechanism offered. That is right as long as the
announcement comes from the one that has to make it — only it is not
authenticated. It does come over TLS, but TLS shows only that the far side has a
certificate of a trusted CA, and the classic man in the middle has one. Whoever
follows the announcement alone thereby follows the one who forged it as well:
out of the features the SCRAM offers disappear, left over is PLAIN, and the
client willingly sends the password itself instead of a proof that it knows it.
The same movement as at the STARTTLS downgrade from S4b-6, one layer higher.

`SaslMechanismPolicy` holds two lower bounds that run through the same check:
`Minimum`, what the caller demands, and `Pinned`, what the last login succeeded
with. The first takes effect from the first frame on and has to be set, the
second takes effect of itself and only from the second connection on.

Two places decide about the value of the whole thing, and both are questions of
order:

- **Checked is before the `<auth/>`, not after the answer.** At PLAIN the
  password stands in exactly this frame. Whoever notices the downgrade only at
  the answer has already given it to the man in the middle, and to break off the
  login afterwards does not take it back off him.
- **Pinned is after the login, not before.** A failure says nothing about what
  this server can do.

That the pinning is a trust on first use stays: does the man in the middle stand
in between at the very first setup already, then it pins his downgrade. Only that
is not the attack that is worth it. The client comes back of itself after every
break, and a break can be forced — it therefore suffices to disturb the
connection and to intercept the *second* login. Exactly that one is covered now,
without anybody configuring anything.

The test server plays the man in the middle by changing `OfferedSaslMechanisms`
between the two connections.

Seven mutations, all struck down:

| Mutation | Struck down by |
|---|---|
| do not check `Minimum` | `TheMinimumHoldsOnTheVeryFirstConnect`, `Minimum_HoldsWithoutAnyPreviousLogin` |
| do not check `Pinned` | `AWeakerServerOnTheSecondConnect_IsRefused`, `TheRefusalHappensBeforeThePasswordGoesOut`, `Pinned_RefusesTheWeakerAndAllowsTheStronger` |
| pin nothing at all | six tests |
| `Strongest` takes the first known instead of the strongest | `Strongest_ReadsTheRankingAndNotTheOrder`, `AStrongerServerOnTheSecondConnect_IsAccepted` |
| check the pinning on equality instead of on strength | `AStrongerServerOnTheSecondConnect_IsAccepted`, `Pinned_RefusesTheWeakerAndAllowsTheStronger` |
| push the check behind the SASL exchange | `TheRefusalHappensBeforeThePasswordGoesOut` and two others |
| the setter accepts an unknown mechanism name | `AnUnknownMinimum_IsRefusedAtTheSetter`, `Minimum_RefusesAnUnknownName` |

The fourth is the one no integration test could have found: the test server
announces from the strongest to the weakest, and there "take the first" looks
exactly like "take the strongest". The difference becomes visible only when a
server retrofits and hangs the new mechanism on at the back — which
`AStrongerServerOnTheSecondConnect_IsAccepted` reproduces, but only after the
unit test had asked after it.

The last is the quietest: an unknown name has the strength 0, and a lower bound
of 0 demands nothing at all. A typing error in `MinimumSaslMechanism` would have
effected silently the opposite of what the caller wrote down — this is why the
setter refuses it instead of taking it.

Not struck down, and demonstrably unreachable at that: to pull the pinning
*before* the login. It would need a failed login followed by a further one — but
every authentication error suppresses the reconnect, and the password cannot be
changed any more after the creation of the connection. The pinned value would be
the same one anyway that `EnsureAcceptable` has just let through.

### D2. The poisonable caps cache ✅ — a hash that was created but never checked

`ver` is no identifier an entity chooses for itself, but the hash over what it
answers to disco#info. This client has always created it correctly — shown
against the test vector from XEP-0115 §5.2 — and did not recompute it a single
time at foreign answers.

With that the cache was poisonable by everybody whose presence arrives here. The
movement is short: the attacker announces in their presence the `node#ver` pair
of a widespread client and answers the following query with a list of their
choice. Under this pair lies their list from then on — and it is handed out to
every further contact that announces the same pair, without that one ever being
asked. The attacker thereby determines what this client believes about third
parties: which encryption they can do, whether they understand receipts, what can
be sent to them.

The computation lay there already, only not reachable:
`CalculateVerificationString` read fixedly out of `LocalIdentities`/
`LocalFeatures`. It is now applicable over arbitrary information as
`VerificationString(identities, features)` — no more than that was needed to make
a checked value out of a created one.

Three reasons lead to an entry not being laid down, and they are not the same:

| Reason | What it means |
|---|---|
| No `hash` attribute | Old form before XEP-0115 1.4; `ver` is a version number there and no hash at all |
| Unknown algorithm | Recomputed can be only `sha-1` |
| Data form in the answer | XEP-0128 goes into the `ver` value, this computation does not know it yet |
| Hash does not fit | The forgery |

Only the last is an attack. The other three are inability — our own or that of
the far side —, and the difference belongs into the protocol: over
`OnCapsRejected` the reason goes out in plain text. Reported is the answer in all
four cases all the same over `OnCapsDiscovered`; it is what this entity says
about itself, and exactly that would come out of an ordinary disco#info query as
well. Refused is only the bundling.

Nine mutations, all struck down. Two of them are the ones it is about:

- **Warn and lay down all the same** — the classic half fix. Five tests fall out,
  because `GetCachedInfo` finds the entry.
- **The calling place drops the `hash` attribute.** Struck down by
  `CapsOfARealContact_AreVerifiedAndCached` alone. Without this test this mutation
  would have survived, and with it the cache would have stayed empty for good
  without anything having gone red — the check would have gone on working, only
  always with the result "not checkable". The test was written expressly against
  this gap and shows incidentally that our own `ver` fits our own disco#info
  answer.

One mutation survived at first and uncovered something in doing so: the check for
a missing `hash` attribute is redundant for the decision — `null` is not `sha-1`
anyway, so the next branch catches it along. It carries the more precise reason
alone. With that stood the choice of striking it or checking the reason; the test
now checks it. A branch whose only purpose is a statement has to be secured over
this statement — otherwise it is decoration.

### D3. The verification string, complete ✅ — and four rules that checked nothing

D2 made a checked hash out of a created one. Only with that did it become visible
what was missing from the computation: it went over identities and features, and
XEP-0115 §5.1 lets two more things flow in — the `xml:lang` of an identity and
the XEP-0128 data forms. Neither ever came out before, because a value nobody
recomputes cannot be wrong either. After D2 the consequence was concrete: every
far side that carries its name in a language or publishes its software
information was refused — not as a forger, but not believed either.

Both are in now, and the proof for it is not self-made: XEP-0115 §5.3 prints a
second vector for exactly that ("Complex Generation Example", two identities that
differ only in `xml:lang` and name, plus a softwareinfo form with a multi-valued
field). It is reproduced exactly, and as at the simple vector a second test checks
that the printed `ver` value really is the SHA-1 hash of the printed S string.

To that come the three rules of invalidity from §5.4: the same identity twice,
the same feature twice, two forms with the same `FORM_TYPE` or a `FORM_TYPE` with
several values. That is no formal strictness. The verification string arises
through an answer being carried over into *exactly one* string; where duplications
stand, there is more than one — and with that a second answer can be built to a
given hash. The multi-valued `FORM_TYPE` is the clearest case: the field itself is
not appended along, so the second value disappears without trace from the
computation.

Fourteen mutations. Ten fell at once. **The four rules from §5.4 all four
survived** — and the reason is the sort of self-deception this procedure is there
for: my test announced a `ver` value the ambiguous answer did not fit anyway. So
the comparison of the hash struck it down already, and the rules it was about
never ran. The test now announces the value the ambiguous answer *really* yields —
with which only these rules can still stop it. After that all four fell.

A test that reproduces an attack has to let the attack succeed as far as the
place that is to catch it. Otherwise it checks the sentry in front of it.

And one that would not have arisen at all without a mutation pass:
`RespondInfoAsync` gives out the `xml:lang` of an identity — checked that was by
nothing, because our own identity carries none. The way there leads over two
files: announcement and answer. Do they not agree, then this client is a liar for
everybody who checks under §5.4.
`AnIdentityWithXmlLang_SurvivesTheRoundTrip` lets both run against each other.

### D4. SASLprep, complete ✅ — tables one does not copy out

The preparation of user name and password consisted of one line: NFKC. That is
one of four steps. Missing were the mappings (a soft hyphen in the password
stayed standing instead of disappearing), the prohibition tables (a control
character went through) and the bidi check entirely.

The consequence was not that somebody got in who should not, but the opposite: a
password outside of ASCII was prepared differently here than at Prosody or
ejabberd, and the login failed without anybody being able to say why. The same
typed password, two different keys.

To that came a second version of the same abridgement: client
(`SCRAMAuthenticator`) and server (`XMPPCredentials`) each normalised for
themselves. Two copies of the same procedure are two opportunities to run apart;
now it is one.

**The tables are not copied out but generated.** RFC 3454 carries about nine
hundred code point ranges, of those 396 alone for the ones not assigned in
Unicode 3.2 and 360 for the right-to-left characters. A typing error in it would
be practically impossible to find — it comes out only when a particular character
appears in a password, and then as a login that fails without a reason.
`tools/stringprep/generate.py` reads the RFC and writes
`Jabber/Auth/StringPrepTables.cs`; whoever doubts the tables lets it run and
compares.

That the tables are fixed to Unicode 3.2 is in doing so no backlog but the point
of the thing — and `UnassignedCodePoints_AreRefused` shows it at U+0221, which
.NET has long known as a Latin small letter and RFC 3454 does not.

Eleven mutations, ten struck down at once. The eleventh is the instructive one:
**the client may send PLAIN unprepared, and everything stayed green.** The reason
is that the server prepares what arrives at it — the login succeeds one way or
the other, and my test looked only at it. Covered with that was the server half,
not the one of the client. Against a server that relies on the preparation of the
client we would have run aground without a test having noticed it. Now the test
checks what stands on the wire instead of what comes out at the end.

Twice in a row the same error in my own tests: in D3 I let the attack fail too
early, here I let the proof run over the wrong half. Both are tests that look at
the result instead of at the way — and both would have passed without a mutation
pass.

By the way, but not incidental: `Verify` catches a failed preparation and reports
a failed attempt. What stands in a PLAIN `<auth/>` is determined by the far side;
a control character in it may not knock the server over.

### D5. JIDs under RFC 7622 ✅ — and the message on the wrong device

The comparison of two JIDs ran everywhere over `OrdinalIgnoreCase` on the whole
string. Under RFC 7622, section 3.4 however only the local and the domain part
are independent of the spelling, the resource part is not.

The error was not theoretical, and it had an ugly shape. The giving out of
resources in the server has always compared ordinally — `Mobile` and `mobile`
were two different devices for it, and the second login therefore got through
instead of being refused as a conflict. Only the *looking up* of a session did
not do it. The server therefore accepted two devices and afterwards delivered the
traffic of the same one to both: the message landed on the wrong one, and at the
sender everything looked like success.

`JidUtilities` is now an implementation of RFC 7622 instead of one line
`ToLowerInvariant`: split up in the order from section 3.2, prepare each part
after its PRECIS profile, maximum lengths in octets, compare part by part.
Checked against both tables of examples from section 3.5.

The class membership of a code point is approximated — out of the Unicode
category and the compatibility decomposition instead of out of the derived
properties under RFC 8264. That is named in the README, together with what stays
outside because of it.

One deviation is deliberate and has a test of its own, so that it has a place at
which it comes out: example 18 (a leading space in the resource part) is
accepted. The table carries it as a non-JID, but in the part with the rules
nothing of the kind stands — the OpaqueString profile allows spaces. For a router
accepting is the more careful choice: to refuse an address other servers hold to
be valid loses messages, and ours at that.

Twelve mutations, nine struck down at once. **Three survived, and all three for
the same reason: the test case already hit an earlier rule.**

| Mutation | Why it survived at first |
|---|---|
| Split at the last instead of at the first `/` | My example had only one slash |
| Allow compatibility characters in the local part | The Roman four falls over its category already |
| Allow an empty resource part | Example 19 has *both* parts empty; the local part is checked first |

That is the same sort of self-deception as in D3 and D4, now for the third time
and in three forms at once. The common denominator can be named clearly by now:
**an example out of a specification is no test yet.** The tables are built for
demonstrating, not for separating — a line may happily offend against three rules
at once. A test that is to secure a particular rule needs a case that violates
exactly *this* one.

Fixed with `juliet@example.com/foo/bar` (the case section 3.4 names itself), the
ligature ﬁ (a small letter that decomposes compatibly into "fi") and the two
empty parts each for itself.

### D6. Our own extended information ✅ — and a window the test itself tore open

Foreign XEP-0128 forms this client has read since D3; own ones it delivered none.
`DiscoManager.LocalForms` closes the gap, and `DiscoForm.SoftwareInfo` builds the
usual case from XEP-0232.

Two things about it are decisions and no matters of course:

- **The list starts empty.** What stands there every contact learns unasked, and
  software, version and operating system are exactly the pieces of information
  from which a device can be recognised again. A default that publishes something
  would be a default against the user. `WithoutOwnForms_NothingIsAnnounced` holds
  that fast.
- **What is not given becomes no empty field.** "I say nothing about my operating
  system" and "my operating system is called the empty string" are two different
  statements; only the first is meant, and the second would yield a different
  hash.

Seven mutations. Six fell at once — among them both halves that belong together:
the form not into the answer (the hash does not fit then) and the form not into
the hash (the answer does not fit then). Both times we would have been a forger
for every checking far side, at completely honest information.

The seventh survived at first and is again the same sort: "not given becomes an
empty field", applied to `software` — a field my test always filled. Checked was
the rule only at the one field I had left out. Now one test checks all four
singly.

**And a find that did not come out of the mutation pass, but out of a single red
run:** `OwnDataForm_SurvivesTheRoundTrip` failed once in about five runs. The
cause is no error in the code, but a property of the protocol the test itself
brought about. Alice changes her information after connecting and sends a new
presence; between the two lies a window in which the old `ver` value is announced
and the new answer would already be given. Whoever asks in it gets a deviation
reported rightly — exactly what D2 built in.

The test now waits until the new presence stands at the server before Bob comes
along. The same grip into the window had sat in
`AnIdentityWithXmlLang_SurvivesTheRoundTrip` since D3 without ever coming out; it
is fixed along.

That is the addendum to the rule from D5: a test setup can produce a situation
that does not exist at all in the intended course of events — and then it is not
the code that is to be changed, but the setup.

### D7. Roster versioning ✅ — and two tests that deceived themselves

RFC 6121, section 2.6: the client names the version it has cached, and gets an
empty result when it still holds. The roster is the biggest thing that goes over
the wire at the login, and it changes rarely.

The version is **computed, not counted** — a hash over the content. A counter
would have to be stored with the account and would survive a restart only if
somebody thinks of it; the hash needs no store and stays right even when somebody
changes the roster past the file. It moreover has a property a counter does not
have: does the roster go from A to B and back to A, then the version is the old
one again — and that is right, for the intermediate state of the client is right
again after all.

Everything hangs on a subtlety that easily comes out wrong: "unchanged" is a
result **entirely without** a `<query/>`. A `<query/>` without children means on
the other hand "your roster is empty". Whoever confuses the two deletes the
contact list of the user — the mutation that does exactly that stands as M2 in the
list.

**A find even before the mutation pass.** The first test run was red, because the
server read the `ver` with `Attr` — and `Attr` is anchored on the root element.
The attribute sits however at the `<query/>`, not at the `<iq/>`. The check looked
completely right and always read `null`; without the test the versioning would
have stayed without effect on the server side without anything having come out.
Now there is `QueryAttr`, and the comment there names the trap by its name.

Thirteen mutations, all struck down — announcement, empty result, version in the
result, version in the push, taking over on both ways, the doing without an
announcement, and one field each that falls out of the computation.

**Two tests deceived themselves in doing so, and the second deception was my
repair of the first.**

`ARosterPush_CarriesTheNewVersion` failed occasionally under full load. Cause:
`AddContactAsync` is two things — a roster set and a `subscribe` —, so *two*
pushes come. The test stopped at the first and then compared against a server
state that had already run on.

My first repair — wait for agreement instead of for a change — was worse than the
error: at the start both sides stand at the empty roster, so they are in agreement
already. The waiting condition was fulfilled before anything had happened, and
the test *always* failed afterwards. Right is both together: changed **and** in
agreement.

That is the third form of the same thing in four commits, and it has now earned a
name: **a waiting condition the initial state already fulfils does not wait.**

Noticed by the way and not fixed: a full roster is mixed into the cached one
instead of replacing it. A contact removed while the client was signed off
thereby stays standing. That is an error of its own with a counter-check of its
own and stands under "Later".

### D8. The contact one does not get rid of ✅

Noticed at D7, fixed now: the result of a roster query was *mixed into* the cached
roster. It is however the state and no addition (RFC 6121, section 2.1.4) — what
does not stand in it does not exist any more.

The way to the damage is everyday: a contact is deleted at another device while
this one here is signed off. At the next login the server does not send them any
more — and nobody takes them out. They come back and cannot be removed from this
device any more: an attempt to delete creates a push with `subscription='remove'`,
the entry disappears, and at the login after next it is there again. In running
operation nothing comes out, because there the push always comes.

`Roster.ReplaceAll` is called what it behaves like and is called exclusively for
the result — never for a push. That is the point at which the thing could tip
over: on the wire both look the same, a `<query/>` with `<item/>`. Whoever treated
the push the same way deleted the whole remaining roster at *every* change. That
is what `ARosterPush_DoesNotReplaceTheWholeRoster` stands there for, and the
belonging mutation M5 is the only one that knocks over exactly this one test.

Five mutations, all struck down.

Two attempts the push test needed however, and both times it was down to my
triggering the change at the wrong place: an intervention past the account
(`SetRosterEntry`) creates no push, an `AddContactAsync` creates two at once.
Needed is exactly one roster set from the client — then comes exactly one push
with exactly one element. That too belongs to the rule from D5: the setup has to
produce the situation that is to be checked, and not one that looks like it.

**An existing test had to be touched for that**, and that is worth mentioning
because it looks like a convenient adjustment. `RosterPushAfterBind_IsApplied` let
the server push a contact in the setup phase that its own roster did not contain.
After that comes the result, and the result is the state — the contact therefore
disappeared again, and the test went red.

Not the test was too strict, but its server was impossible: XMPP delivers in order
on a stream, a push *before* the result is thereby older than the result. A server
that announces an entry it does not itself carry contradicts itself. The contact
now stands in the roster of the account as well; checked is still the same thing,
namely that a stanza from the setup phase does not get lost.

That came out only in the full pass — the filtered runs during the work did not
contain this test. Three full runs in a row, each with the same failure: no
flickering, but a regression, and without the full pass it would have gone along.

### D9. The resending asks afterwards ✅ — and the stopgap from D7 falls away

In D7 `TheResumedCountPreventsADoubleDelivery` went red once under full load. I
lengthened the waiting time back then and noted openly that the cause is not
found. It is now, and the waiting time was the wrong answer.

`ResendUnackedAsync` sends everything open out once again after a resumption —
and asked after nothing afterwards. The `<resumed h='…'/>` has emptied the queue
only as far as the state of the server; what was open beyond that waited for an
`<a/>` that never came of itself. The server acknowledges when it is asked, and
asked has the keepalive alone.

With that there were two versions of the same error:

- **Keepalive on** (the default): the queue stays standing until the next `<r/>`,
  that is, up to 25 seconds. Annoying, but bounded.
- **Keepalive off**: it stays standing for ever. And at every further resumption
  everything in it goes out once again.

Why that came out only under load: whether anything stays open at all after the
`<resumed/>` depends on whether the server had already processed everything at
the break. On a quiet machine it had — and the queue was empty without any doing.

**The test that could have shown it covered it up.** In R7 there stood a
`RequestAckAsync` by hand in `StanzasLostInFlight_GoOutAgainAfterResumption`. I
had written it there because the queue did not become empty otherwise — and
exactly that was the finding I read as a need of the test instead of as an error.
The call is gone; without the correction the test is red, with it green.

Two mutations, both struck down by this test: do not ask afterwards at all, and
ask before the resending instead of after it. The second is the finer one — an
`<r/>` before the resent stanzas fetches an acknowledgement about the state
*before*, and the queue stays standing just the same.

The lengthened deadline from D7 stands at the default again.

The lesson is more uncomfortable than the ones from D3 to D5. There tests measured
something not; here a test **steered round** a real error, and I wrote the
steering round myself and even gave reasons for it in the commit. When a test
needs a helping hand so that it runs through, the first question is not how best
to formulate it, but why it needs it.

**A second race independent of that** came to light at the check and is fixed
along: `TheClientResumesInsteadOfBindingAnew` went red in one of four full runs,
with the message "the stream was negotiated anew". That held true and said nothing
about the checked code. The cause is the order between two clocks: the client
comes back after its reconnect period, the server lays the broken-off session
aside at a beat of its own. Is it not that far yet, then the `<resume/>` finds
nothing before it and the client binds anew — acted rightly, only not what the
test wanted to check.

`KillAndAwaitParked` now waits for `ResumableStreamCount > 0` at the three places
at which a successful resumption is the precondition. Does it fail all the same,
then the reason stands in the message.

Whether this race existed before already is open: four runs on the state of D8
stayed green, four with the correction yielded one red — at a single event that
cannot be told apart. A connection with the additional `<r/>` cannot be seen (as a
nonza it is not counted along and goes out only after the start of the receiving
loop), but it is not ruled out with that.

### D10. Waiting for an event instead of for silence ✅

`IqWithoutId_IsNotAnswered` was the third flaky test of this series and the only
one whose flakiness sat in the arrangement from the start: it waited a second for
the number of frames received by the client *not to rise at all*. With that it
counted along everything that had nothing to do with the checked IQ — every setup
frame that was still on its way —, and under load one of them was among it at some
point.

A negative proof needs no waiting time when there is an event it can be fastened
to. On a stream things are processed in order: after the IQ without an `id` a
second one now goes out that *has* to be answered. Is its answer there, then the
client has already had the first in hand and decided — and then the finding that
no `type='error'` is among it suffices. No `WaitUntil` over a second, no dependence
on load, and the test is faster by the way.

One mutation, struck down: drop the check for the missing `id` and answer with
`id=''`.

Two of the three flaky candidates from D7 to D9 were real errors in the code, this
one is one in the arrangement of the test. The rule behind it: **whoever wants to
check that something stays out needs an event after which it must have stayed
out.** A deadline is only a substitute for that, and a poor one.

At the securing a fourth came along that is expressly <b>not</b> fixed here:
`AStolenId_DoesNotHandOverTheStream` ran into the timeout in one of seven runs at
the waiting for `ResumableStreamCount == 1` — the server had not laid the
broken-off session aside within ten seconds. Alice has `maxReconnectAttempts: 0`
there, so she does not come back and cannot clear the entry away herself; an
explanation I do not have. After D9 a longer deadline would be exactly the wrong
answer, and to write down a supposition would be worse than the open question.
Stands under "Later".
*(Addendum: found in D11 — it was no test error.)*

### D11. The resumption belongs to the stream, not to the presence ✅

The open point from D10 is cleared up, and it was no test artefact. `Park`
demanded that the session be <i>available</i>:

```csharp
if (session.FullJid is null || !session.IsAvailable)
    return false;
```

With that two things hung on each other that have nothing to do with each other.
The resumption is promised with `<enabled resume='true'/>` and belongs to the
stream; the presence says something to the contacts about the human in front of
it. Whoever made themselves invisible without ending the connection lost the
promise silently: at the break their stream was not laid aside, their `<resume/>`
got a `<failed/>`, and everything unacknowledged was gone — exactly the loss the
buffer from R2 and R7 was built for in the first place.

The same hit the client whose first presence was still on its way. And exactly on
that hung the flaky test: it broke the connection off as soon as the resumption
was promised, and that is in the setup of the client *before* its first presence.
On a quiet machine it came in time, under load not always — an error that
disguised itself as a problem of timing.

The condition is gone. For the sign-off, in whose course `Park` sits, that changes
nothing: `TryMarkUnavailable` refuses a never available session of its own accord,
the distinction had long since been taken there. The check in `Park` was therefore
not only wrong but also double.

One mutation, struck down by `AnInvisibleClient_KeepsItsResumableStream`: demand
the availability again.

Three out of four flaky candidates were thereby real errors in the code, one was
an error in the arrangement of the test. That is the yield when one follows up a
single red run instead of repeating it until it is green.

### D12. The type of a message ✅ — and the receipt before an audience

RFC 6121, section 5.2.2 knows five types of messages. This client knew one:
everything arrived alike, and the recipient could not distinguish the headline of
a news source from the line of an acquaintance — and the one out of a room not
from one directed at them alone. Only `error` was separated already, because an
error stanza would otherwise have run through as a chat line.

Where that concerns not the display but the behaviour, it becomes unpleasant:
**the client acknowledged every message, the one out of a room as well.** The
sender there is the room and not a human; the receipt would go to the room, and
that hands it on to everybody. Out of a silent acknowledgement would become a
speaking up before an audience — at twenty present four hundred receipts for
twenty lines. At the headline the RFC says it itself: "no reply is expected".

`MessageType` now carries the type as far as into the application, and
`ExpectsAReply` decides at one place whether an answer is given of itself — in
both directions: whoever writes into a room no longer requests an acknowledgement
either (XEP-0184, section 5.3 expressly advises the sender against it).

The default is a MUST and no matter of taste: is the attribute missing **or is its
value unknown**, then the message counts as `normal`. The reason lies in the
future — a later extension is to arrive at old recipients as an ordinary message
and not to disappear.

Seven mutations, all struck down.

The test needed a second attempt, and the error was an old acquaintance in a new
garb: I observed the receipt over `OnReceiptReceived` at the sender — and the
event fires only for messages the client itself has sent off over
`SendMessageAsync`. At a raw stanza the receipt counts as an attempt at forgery
and is discarded. Observed is now what the recipient sends out, and with that the
way instead of the effect.

Not touched: the type-dependent delivery rules of the *server* from section 8. The
test server still delivers alike for all types. Stands under "Later".

### D13. The delivery rules of the server ✅ — and the address decides too

The client half from D12 has made the server half visible: RFC 6121, section 8.5
makes the delivery depend on the type of the message, and this server delivered
everything alike.

Four rules, two of them MUST:

| To the bare JID | Behaviour |
|---|---|
| `groupchat` | never deliver, `<service-unavailable/>` to the sender |
| `error` | discard silently — an error on an error would be the beginning of a loop |
| `headline` | to **all** resources with a non-negative priority |
| `normal`/`chat` | to one resource |

To that the priority, which did not exist at all before: a resource with a
negative priority gets nothing that went merely to the account. Exactly for that a
client sets it — the second device stays addressable directedly and keeps out of
the rest.

**The address decides too, and that cost me an attempt.** My first version refused
`groupchat` and `error` unseen. Section 8.5.3.1 says however for a *matching
resource*: "For a message stanza, the server MUST deliver the stanza to the
resource" — without a distinction by type. And that is no special case but the
normal one: a room delivers to `user@server/resource`, not to the account. My rule
would have made the room function unusable and swallowed every error answer.

It came out in that two tests from D12 went red — those that sent a room message
to a bare JID. They too were wrong: this addressing does not exist at a
rule-conformant server. They now go to the full JID, the way a room would do it.

Eight mutations, all struck down — among them the finest: to apply the priority to
directed messages as well. It looks like thoroughness and takes from the negative
priority exactly what makes it what it is.

Not fixed and noted: without a reachable resource section 8.5.2.2.1 demands for
`normal` and `chat` a store or an error. This server has no store for the absent
and discards silently — for the three other types that is right, for these two it
is not.

### D14. The offline store ✅ — and the third way that does not exist

The open point from D13. Section 8.5.2.2.1 puts two ways beside each other and
forbids the third:

| Without a reachable resource | Prescription |
|---|---|
| `normal`, `chat` | store **or** `<service-unavailable/>` to the sender |
| `groupchat` | MUST `<service-unavailable/>` |
| `headline`, `error` | MUST discard silently |

The third way — to discard silently what would have to be stored or refused — was
exactly the one this server went. And it is the most unpleasant of all: the sender
holds their message to be delivered, the recipient has never learned that it
existed, and **nobody can notice the loss**. An error that hides itself is worse
than one that makes a noise.

Both permitted ways are there now, because they bound each other: without a store
the refusal would be the rule, without a refusal a store that has run full would
have no way out. `StoreOfflineMessages` chooses between them — switched off the
server is not less rule-conformant, only less convenient.

**Two places lead into the store, not one.** The second is section 8.5.3.2.1: a
`chat` to a resource that does not exist is treated as though it had gone to the
account. The exception looks quirky and hits everyday life — a client answers to
the full JID it last saw, and if the partner in the conversation has changed
device in the meantime, that one is gone. For the other types it stays at the
silent discarding: whoever writes to a full JID means this resource; at a
conversation that is a shortcut for "the one I am talking to", at everything else
a piece of information the sender wanted that way.

To implement only half the exception would have been worse than the previous
state: the message would land in the store while the recipient sits beside it with
another resource and waits. This is why it stands in a test.

**The limit refuses and does not displace.** Both directions lose a message, but
only one of them says it to somebody. And a limit that displaces would itself be
the attack: whoever writes the store full would thereby delete foreign post. The
same consideration as at the kept subscription requests from S7.

**Handed in later at every non-negative available presence, not at the
*becoming* available** — unlike the kept request directly above. The difference
lies in the store being emptied at the delivering: a second pass finds nothing any
more and can put nothing up twice. And it has a case of its own: a resource that
is logged in with a negative priority and raises it to 0 was available already —
it becomes a recipient however only just now.

Both conditions are necessary, not only the priority. A sign-off resets the
priority of the session to 0, for a signed-off resource has no state to report.
Whoever asks only after the priority empties the store into a stream that is just
taking its leave.

To that three things without which the store is only half of use: the XEP-0203
stamp (without it a message from yesterday claims to be from now), the surviving
of a restart (an accepted sender may rely on it) and the announcement as
`msgoffline` in disco#info (otherwise a client would have to conclude from the
staying out of an error that something was stored — and an error can be late).

New at the client: `PresencePriority`. Without it a client cannot say how much it
is meant when a message goes to the account — and the negative branch of the store
would not have been checkable through the client at all.

27 mutations, 26 struck down. The survivor is the shortcut `if
(_offlineMessages.Count == 0) return [];` in `TakeOfflineMessages`. It is no
statement about behaviour, but a precaution against a writing without a change:
without it every available presence would report a change of the account, and the
file store would write at every login. No test holds it fast, and that is right so
— a test on it would check the file access and not the protocol.

**The instructive failure lay this time in the tool.** One test failed three runs
in a row, on its own as well, after a rebuild as well — and was right after all.
My mutation script sets the file back at the end with `Copy-Item` out of a backup,
and `Copy-Item` takes over the timestamp of the backup. That is older than the
mutated binary; MSBuild held the build to be current and did not compile anew. The
"reproducible" failure ran against the binary of the last mutation.

The lesson is not new, but it had a new disguise: **when a test fails that one has
just written, the suspect is not always the code — it can also be that with which
one measures.** The script now sets the timestamp anew, and every mutation pass
brackets the mutation between two green runs without it.

Not fixed and noted: a message that comes in over the server border still does not
take the way from section 8.5 — it goes straight into the routing. With that
neither the store nor the priorities nor the type rules from D13 take hold for it.
That is no hole the store tore open, but one it makes visible: for the most
frequent case of a message to an absent person — the acquaintance on another
server — the store is not yet responsible.

Likewise noted: XEP-0160 advises not to store a message with exclusively XEP-0085
content (typing state). This client sends none, so there is no way to check that —
the rule would stay untested.

### D15. Incoming S2S stanzas ✅ — and a switch that was there already

The open point from D14, and the bigger of the two: section 8.5 speaks throughout
of an "inbound stanza" and asks nowhere whether it came from a client or from
another server. This server asked it all the same. What came over the border went
unseen into the routing — without a store, without priorities, without a
distinction by type.

With that the gap lay in exactly the most frequent case. The acquaintance on
another server is the rule and not the exception; two accounts on the same
instance are not. Whoever builds an offline store builds it above all for them —
and in D14 it did nothing for them.

Now both origins take one route, `DeliverMessageLocallyAsync`. The whole
difference sits in one parameter: `XMPPSession? origin` is `null` when the message
came from outside, and that alone decides about the `<sent>` carbons — those
belong to the other devices of the sender, and the ones of a foreign account are
not our business.

**Two of my branchings were superfluous, and the clearing up was the instructive
part.** I had first built two ways back for an error answer — into the stream of
the sender if they sit here, otherwise out over the border — and two ways to
determine the sender (`origin.FullJid` or the `from` of the stanza). Both pairs
were the same thing:

- `RouteToAsync` **is** the switch between "here" and "elsewhere"; its own comment
  says that since S4a. A branching beside it was a second answer to an already
  answered question — and two answers run apart with time. It settles the change
  of namespace along the way as well.
- The `from` is checked and not claimed in both cases: at a client the server
  stamps it itself, at a foreign stanza `AcceptFromRemoteAsync` has checked the
  sender domain against the far side. `origin.FullJid` beside it delivered the
  same string.

It came out at the mutations: both branchings could be removed without a test
noticing it — not because the tests were full of gaps, but because the lines did
nothing. **A surviving mutant is not always a missing check; sometimes it is
superfluous code that disguises itself as thoroughness.**

Ten mutations, nine struck down — two of them only at the second attempt, and both
times the test was to blame:

**The presence guard stood at the wrong place.** It was to show that only messages
take the new way. With Bob connected it passed with the mutation that sends
*everything* through the message route as well — for that delivers to a reachable
resource too. The wrong way becomes visible only where the two differ, and that is
the store: a `<presence/>` has no `type`, would thereby count as `normal` and
would lie ready at the next login as a presence from the day before yesterday. The
test now checks with Bob **absent**.

That is a new version of an old rule. "Observe the way, not the effect" meant until
now: look at what goes out. Here it means: **a guard against the wrong way has to
stand where the ways part.** At a place at which both do the same thing it guards
nothing.

**The refusal arrived but was addressed to the wrong one.** To replace the `to` of
the error answer by the address of the recipient survived: delivered it is by the
routing address, and that stayed right. Over the border it does not come out
anyway, because `RouteToAsync` sets a `StampTo` on going out and overwrites the
wrong `to` — at home it does. A client that checks under RFC 6120, section 8.1.1
whether a stanza is addressed to it would discard it silently. The local test of
the refusal from D13 checks that along now.

The one survivor is none about this code: does one leave out the question of the
origin in the offline branch, then the mutant throws a `NullReferenceException`
for a message from outside — and **no test sees it**. The `catch` at the processing
of a frame is meant for broken-off connections and swallows every programming
error along. Because the store is written before and nothing follows afterwards,
the throw stays without consequence. The line is right; the `catch` is the
problem, and it stands under "Later".

Not fixed and noted: presence and IQ from another server still take the straight
way. At presence the difference is small, at IQ it is not — a request to a bare JID
the server is to answer itself under section 8.5.2.1.3; distributed it is at
present to **all** resources, and each one answers. Several answers to one `id`.

### D16. The request to an account ✅ — and two sections, one behaviour

The open point from D15, and the only one of the series that broke a procedure
instead of merely violating a rule.

Section 8.5.2.1.3 says it twice: "the server itself MUST reply on behalf of the
user" **and** "MUST NOT deliver the IQ stanza to any of the user's available
resources". The doubling has a reason. IQ is a question-answer pair, held together
over the `id`, and every request received *must* be answered (RFC 6120, section
8.2.3, rule 3). Whoever distributes it to all resources gets an answer from all of
them — the one asking holds three answers to one `id` in hand and cannot decide
which one holds.

Exactly that this server did: every IQ request to a foreign address went into the
routing, and that distributed to a bare JID to every session it found. At a message
multiple delivery would be a nuisance; here it breaks the procedure.

**The answer is always `<service-unavailable/>`, and that is complete and not
half.** The section demands an answer of its own, "if the semantics of the
qualifying namespace define a reply that the server can provide on behalf of the
user" — and otherwise expressly this error. This server knows no namespace it
could answer in the name of a user; the place for a later one is marked.

**An answer is never answered.** Here two prescriptions stood against each other:
section 8.5.3.2.3 demands for "an IQ stanza" without a matching resource an error
and does not distinguish the type; RFC 6120, section 8.2.3, rule 4 forbids
answering a `result` or `error`. Rule 4 wins: an error on a `result` would go to
somebody who has asked nothing, under the `id` of a question they answered
themselves.

**The difference to the unknown account is instructive.** At a message the server
may under section 8.5.1 keep silent and thereby does not betray which accounts
there are; at a request it has to answer. Nothing is given away all the same,
because the answer is the same as for an existing account without a reachable
resource. Two tests therefore stand beside each other — were the answers
different, the server would have blabbed out a directory of its accounts.

Nine mutations, all struck down — after two rounds, and both taught something:

**Two sections, one behaviour.** I had treated the bare JID case and "full JID
without a matching resource" separately, because the RFC treats them in two
sections. A mutation that lifted the separation survived — and had to survive: the
sections 8.5.2.1.3, 8.5.2.2.3 and 8.5.3.2.3 all demand the same. **Where the
prescribed behaviour is the same, no test can distinguish the cases, and a
branching that does it all the same claims a difference that does not exist.** The
structure of an RFC is no plan of construction for branchings.

What has stayed is one line less: `SessionOf` compares exclusively full JIDs, a
bare JID therefore falls into the error branch of itself. The "MUST NOT deliver"
thereby hangs on a property of another method — held it is not by a check, but by
a test that logs in two resources and passes only when neither sees the request.
The mutation that restores exactly the old error (to all instead of to one) it
strikes down.

**The server address is no user.** A mutation that took the delivery way for users
for requests to the domain itself as well survived at first. It would have answered
`<service-unavailable/>` where the server today keeps silent — and that would be
worse: silence is a gap, an error is a statement, and this statement would be
wrong. A far side that believes it does not ask again. A test now holds fast that
the delivery way for users does not touch the server address.

**A red run that does not belong here, and it stays noted.** In one of four full
runs `TheStreamSurvivesABrokenConnection` failed against a foreign server with
"timeout at the waiting for: the resumed stream". The test drives a client against
Prosody or ejabberd; `XMPPServer` appears in it only as a static waiting aid, so
the changed delivery way not at all. On its own it runs green 4 out of 4 times,
after that two further full runs likewise.

The probable mechanism: the test breaks the connection off and gives the client 15
seconds for reconnecting together with resumption. Under the load of a full run —
many fixtures at the same time, the far side beyond the WSL loopback — that does
not always suffice at exponential backoff. Proved that is not: a single event
cannot separate the explanation from another one. This is why it stands under
"Later" and not as done.

Not fixed and noted: the second half of section 8.5.3.1. Whoever may not see the
presence of the recipient is not to get a request to that one's resource delivered
— the answer alone already betrays that the resource exists. That needs the
recording of directed presence, which does not exist here. Likewise open: a request
from a far side to our own server address (disco#info, ping) stays unanswered; the
answers for that stand in `HandleIqAsync` and want a session that does not exist at
S2S.

### D17. The answer alone is already information ✅

The open point from D16: the first half of section 8.5.3.1. An IQ request to a
resource is delivered only when the one asking may see the presence of the
recipient — otherwise `<service-unavailable/>`.

The reason stands in section 11 and is finer than it looks at first: **the answer
alone is already information.** Whoever asks a full JID and gets a result knows
that exactly this resource is logged in at this moment; whoever gets
`<service-unavailable/>` does not know it. Without the check the presence of a
human could be queried without ever having asked them for permission — and resource
names could be tried through until one answers.

This is why a test also checks that the refusal for an **existing** resource is the
same as for an invented one. Were the two different, the check would be without
effect: the one asking would read out of the kind of refusal what it is supposed to
keep from them.

**Two ways in, and both were necessary.** The roster of the recipient with `from`
or `both` — or directed presence (section 4.6). To take only the roster would be
too strict for the most frequent case of all: a conversation with somebody who does
not stand in the roster begins with one showing them one's presence (section 5.1).
Whoever has done that loses nothing more through an answer.

The list for that is new and follows section 4.6.1 word for word: per resource,
emptied when the user signs off, and an entry disappears as soon as directed
`unavailable` presence is sent to it. Both are MUST rules, and both have the same
reason as the check itself: a permission one cannot take back is none.

**The direction in the roster is easy to confuse, and `both` covers the confusion
up completely.** Asked is the half of the **recipient**: "that one may see me"
(`from` or `both`). A `to` means the opposite and would give the information to
exactly the wrong side — to everybody the recipient watches, instead of to
everybody who may watch them. At `both` both halves are right, and an
implementation that reads the wrong one does not come out. The test therefore sets
`to` first (refusal) and then `from` (delivery).

**Three existing tests documented a leak without noticing it.**
`PingBetweenClients_MeasuresRoundTrip` pinged a stranger, and two tests from D16
asked a foreign resource. All three passed only because the server did not know
the rule — a ping between two strangers is exactly the case it refuses. They now
make contacts first, which is moreover the more realistic setup.

Ten mutations, all struck down. Three of them the suite would not have held
before:

- Read the wrong roster half — struck down only by the new one-sided test.
- Note the directed presence with the full JID instead of with the bare JID —
  struck down only because a test writes to the full JID. Both forms now appear,
  because a client sends both.
- Apply the check to `result` and `error` as well. That looks like thoroughness
  and offends against the second half of the same section: "For an IQ stanza of
  type 'result' or 'error', the server MUST deliver the stanza to the resource."
  An answer belongs to the one who asked, and that one has had their permission
  with the question already.

Not fixed and noted: the SHOULD part of section 4.6.1 — an entity that sends us
`unavailable` is to disappear from the list. And section 4.6.3, rule 2: does the
resource become unavailable, then the sign-off is to go to every entity it has sent
directed presence to. The list for that exists now; the sending is missing.

### D18. A `catch` without a filter ✅ — and a measurement that turned the task round

The point from D15: around the processing of a frame there stood a `catch` without
a filter, with the note "connection broken off - in the test the normal case". I
wanted to narrow it to the exceptions a break really creates — and measured first.

**The measurement turned the task round.** I replaced the catching by an appending
to a file and let the whole suite run: **not a single exception.** The note no
longer held; the break has long since been caught elsewhere (`SendAsync` asks
`IsClosed`, Hermod delivers a `SentStatus` instead of throwing). What the catching
still achieved was exclusively the swallowing of programming errors.

With that the planned solution falls away. A list of exceptions a break "really"
creates would be guessed — and a branch no test reaches is exactly the sort of
precaution that covered the error of back then. There is nothing to filter.

**To remove it without replacement would have been wrong as well**, and that I
likewise looked up instead of supposing: Hermod catches above every exception out
of `ProcessTextMessage` and writes it away with `Logger.LogError`. Without our
catching the error would therefore wander from "discarded silently" to "in a log no
test looks at". Better, but not the solution.

The solution is **visibility**: `OnInternalError` reports session, frame and
exception; nothing further is thrown, nothing changes about the behaviour of the
server. And in the test suite a guard hangs on **every** test that treats every
report as a defect. Where such an error occurs one does not know beforehand — a
test of its own for it would guard only the way it goes itself.

**The proof is the mutation of back then.** The D15 survivor — leave out the
question of the origin before the `<sent>` carbons, which throws a
`NullReferenceException` for a message from outside — is now struck down by **six**
tests. For the first time in this series a step makes a survivor named earlier
mortal after the fact. The list of the named exceptions goes from six to five.

Five mutations on our own lines, all struck down — one only at the second attempt,
and it is the most interesting: **a guard nothing sets off is itself unguarded.**
The mutation "the guard always lets through" survived every test. It had to: where
no error is reported, a guard without effect behaves exactly like an effective one,
and a test that *has* to fail cannot be written as a passing test. Only the
separation of `Watch` (wiring) and `Record` (recording) made the guard directly
questionable — the same trap as at the old `catch`, only one level higher.

New and given reasons for: `FailFrameHandling`, a switch whose whole task is a
failure. Without it the way of reporting would be reachable by no test — the same
reason as at `SwallowClientStanzas`, and exactly the defect at which the old
catching stayed unnoticed for so long.

Not fixed and noted: the guard hangs on `AXMPPTests` and on the three fixtures that
deliver stanzas between two of our own servers (`FederationTests`,
`CrossDomainSubscriptionTests`, `RemoteDeliveryRulesTests`). Further fixtures run
servers of their own without being guarded — there it still holds that a
programming error lands only in Hermod's log. *(Fixed in D19.)*

### D19. The remaining fixtures ✅ — the guard where the server arises

The open point from D18. It was not nine fixtures, as noted there, but **eleven**:
`AccountStoreTests` and `AForeignPeerFederationTests` I had overlooked in the list.
It came out at the counting up of the places of creation, not at the reading of my
own note — a list one writes out of one's head is no stocktaking.

Now every server in the suite is guarded: `AXMPPTests` plus fourteen fixtures that
run their own.

**Wired over `Watched(…)`, not over a line of its own.** The three from D18 had
`_guard.Watch(_links)` standing separately under it; that is a second place one
forgets at the next server. `Watched(new XMPPServer(…))` gives the server back and
puts it under the guard — with that it stands where the server arises, and the
three from D18 are brought to the same form. Several fixtures create their servers
not in the SetUp anyway, but in the middle of the test; for those there is no other
usable place.

**Two fixtures needed a new `[SetUp]`**, and the reason is a property of NUnit that
is easy to overlook: a fixture instance is reused for all its tests. Without
`Reset()` the next test would take the report of the previous one along and fail at
a foreign error.

Three mutations, all struck down — all three on the same point: that `Watched` is
no pass-through. Hang no guard on, give a different server back, or short-circuit
the passing on in the test base. Checked that is on the real way: a second server
gets a client, fails on purpose, and the report has to arrive at the guard of the
same test. Without this test all eleven fixtures would be unguarded without a
single other test noticing it — where no error occurs, a missing guard looks like
an effective one.

**The third measurement, and the most complete:** a full run with both foreign
servers, every server of the suite guarded — **not a single report.** The old
`catch` was dead ballast across the whole suite, and that now stands not on one
measurement but on three.

Honestly noted: the wiring itself no test holds. Would somebody take the
`AssertClean()` out in a single fixture, it would not come out — a test for that
would have to set off an error in every fixture. Secured it is by a check of the
source: in the test project there stands no `new XMPPServer(` without `Watched(…)`,
with exactly two wanted exceptions — the server of the base, which is guarded in
the following line, and the auxiliary variable of the test that checks the return
of `Watched`.

### D20. A promise that ends ✅ — section 4.6.3, rule 2

The open point from D17: does a resource become unavailable, then the sign-off
goes to the recipients of its directed presence as well.

The rule closes a gap that nobody notices otherwise. Whoever shows a stranger
their presence does **not** stand in that one's roster because of it — and without
this way would never get an end. The stranger would carry the resource as present
for ever. And that is the rule, not the exception: a conversation with somebody
who does not stand in the roster begins under section 5.1 with exactly that. Since
D17 who may ask this resource anything at all hangs on the same list as well
(section 8.5.3.1) — a promise that never ends would thereby be doubly unpleasant.

**Two ways lead into unavailability, and the second is the more frequent one.**
The client's own sign-off, and the break of the connection, at which the server
creates it in their name (section 4.5.2). A client mostly disappears without
taking its leave; did the sign-off go only to the roster, then it would be exactly
then that the stranger stayed behind.

**The restriction to the roster is no formality.** Whoever stands in the roster
with `from` or `both` gets the sign-off over the ordinary distribution already.
The RFC narrows rule 2 to entities that do *not* stand in the roster that way for
the same reason — came it twice, a client that counts presence instead of
replacing it would get confused.

**The addition in brackets coincides with the list.** "if the user has not yet
sent directed unavailable presence to that entity": a directed sign-off takes the
recipient out of the list (section 4.6.1), and what does not stand in it is not
notified. Two prescriptions, one implementation — and a test that holds both at
once.

**Giving out and emptying in one call**, `TakeDirectedPresenceTargets`. That is
the core of the design: section 4.6.1 demands the emptying at the signing off,
rule 2 demands sending the sign-off to exactly these recipients beforehand. Were
they two calls, the second could be forgotten — this way nobody gets at the
recipients without emptying the list, and nobody empties it without holding it in
hand.

With that a negligence from D17 is fixed as well: the emptying stood there in
`RecordPresence`, that is, **before** the place that needs the list — and the way
over the break of the connection did not empty it at all. A stranger was allowed to
go on asking a broken-off resource.

Six mutations, all struck down — one only at the second attempt, and it is the
instructive one: **to fetch the list at *every* presence instead of only at the
sign-off.** No test survived that not, because none sent an ordinary presence after
the directed one — the order that is the rule in operation. A client reports a new
presence at every change to "away"; whoever empties the list in doing so takes both
from the other side in the middle of the conversation, the sign-off at the end and
the right to ask.

The lesson to that: **my tests let the client do exactly one thing per section, and
the mutation lived in the gap between the sections.** A test that checks only the
order it has built itself does not check the one that occurs.

A fixture of its own, `DirectedPresenceTests`. At first the tests stood in
`IqDeliveryRulesTests`, because the list had arisen there — they check however the
delivery of presence and not the one of IQ, and a test belongs where what it is
about is.

### D21. Whoever goes loses their place ✅ — and a reason that was wrong

The last open point at section 4.6: the SHOULD part of 4.6.1. Whoever sends the
user a sign-off disappears from that one's list of directed presence. With that the
section is complete.

**The two halves of the sentence look similar and mean the opposite.** The MUST
concerns our *own* revocation — "any entity **to which** the user sends directed
unavailable presence" —, the SHOULD the counter-direction: "any entity that
**sends** unavailable presence **to** the user". The other one goes, and with that
the temporary relationship is at an end as well. It becomes visible over section
8.5.3.1: without this way a returner would keep their right to ask although nobody
has shown them anything any more.

Looked at is the **receiving** and not the sending, for exactly so the rule is
formulated. The call therefore stands in `RouteToAsync` — the one switch through
which every stanza to a local address runs — and additionally in the two broadcast
loops that send directly to the session.

**And here lay the instructive error, this time not in the code but in my
reasoning.** Two mutations survived: the two broadcast loops. I had written into
the code that the forgetting is without a visible consequence for them — "whoever
stands in the roster keeps their right to ask over the roster". That was wrong,
because I had confused the two roster halves:

- That Alice's sign-off reaches Bob over the ordinary distribution is decided by
  **Alice's** roster: Bob stands there with `from`.
- Whether Alice may ask Bob anything is decided by **Bob's** roster.

At a one-sided roster — Alice's half filled, Bob's empty — the sign-off therefore
arrives while the right to ask hangs on the list alone. The way is very well
observable. Two new tests, both mutations struck down.

The lesson is more unpleasant than the usual ones: **a plausible-sounding reason
for "not observable" deserves the same check as the code.** Had I left it standing,
two named exceptions would have landed in the list — with an argument that did not
hold even at the writing down. The mutation pass refuted not the code but the
comment.

Seven mutations, all struck down.

### D22. The stream ends ✅ — a decision that has been taken differently

D18 made the failure at the processing of a frame visible and noted the going on
expressly as a **decision**, not as a gap. The decision has now been taken
differently: the stream ends with `<internal-server-error/>`.

The reason is the state. What the frame was to change is half changed, and nobody
knows how far — the client reckons with a state the server no longer has. Of all
errors the one that most probably leaves state behind stayed the only one without
consequences. Section 4.9.1.1 leaves no choice afterwards either: "Stream-level
errors are unrecoverable."

And the client loses nothing in doing so: `internal-server-error` counts as
repeatable, it builds the stream anew and begins with a state both sides are in
agreement about. That is more than a stream running on with a half-processed stanza
gives it.

**Three steps, and the middle one is the one one forgets over WebSocket.** Stream
error, then `<close/>` (RFC 7395, section 3.6 — it stands for the
`</stream:stream>`), then the connection. Without the `<close/>` the client sees a
socket that falls shut without a farewell, and that is a network failure and no
ended stream. Exactly this line survived a mutation at first: the stream error was
out already, and `OnStreamError` fired without it as well. Now the test checks the
frame on the wire.

**A test has replaced its opposite, and that is no contradiction.**
`TheConnectionSurvivesAReportedFailure` held fast in D18 that the stream runs on —
right for the decision of back then. In its place there now stands
`TheStreamEndsWithInternalServerError`. What remains of it is the second half of
its statement: the failed frame may not be delivered on a detour after all; that
now stands as a test of its own.

**A second test needed a correction, and the reason is instructive.**
`ASecondServer_IsWatchedThroughWatched` waited for the report about a *particular*
frame. Since the stream ends after the first failure, it hangs on chance which
frame that is — our own message or an `<a/>` of the stream management. The test
thereby checked the order of the frames instead of the wiring and now waits for
*any* report; from another server it cannot come. **A test that looks more closely
than necessary checks something other than meant at some point.**

Six mutations, all struck down — one only at the second attempt (the `<close/>`).

Not fixed and noted: `SendStreamErrorAsync` still sends only the error, without
closing. Section 4.9.1.1 demands both, and the distinction to `FailStreamAsync` is
a convenience for the callers in `S2SStream` and in the tests. *(The half-sentence
about `S2SStream` was wrong — see D23.)*

### D23. A choice that does not exist ✅

The point from D22: `SendStreamErrorAsync` sent the stream error without closing
the stream. Section 4.9.1.1 demands both, and in one go at that.

**First the stocktaking, and it refuted my own note.** In D22 I had written that
the separation is "a convenience for the callers in `S2SStream` and in the tests".
`S2SStream` has a method of **its own** with the same name and never calls the one
of the session — and its own has always closed the stream (`MarkClosed`). The
session variant was the only exception in the house, and of all things it carried
the same name as the right version beside it. That was the actual trap.

Left over were two callers, both tests — and both made up for the closing directly
afterwards with `session.Kill()` by hand. **There was therefore not a single caller
that needed the separation.** A choice nobody takes should not be offered by the
interface.

This is why no third method, but one fewer: `SendStreamErrorAsync` now does both,
and `FailStreamAsync` from D22 is gone again. With that the methods of the same
name in `XMPPSession` and `S2SStream` are not only called the same, they do the
same as well.

The two tests are lighter by their `Kill()` — and truer: they now reproduce a
rule-conformant server and not one that sends an error and afterwards pulls the
socket away separately.

Three mutations, all struck down. The revealing one is the first: that the closing
really happens is held by no test of its own, but by
`RecoverableStreamError_IsReportedButAllowsReconnect` — a reconnect presupposes
that the connection is gone. The test stood there for a long time and has got its
second purpose only now.

**The lesson stands in D19 already and repeats itself here word for word:** a list
one writes out of one's head is no stocktaking. Back then it was nine fixtures
instead of eleven, this time a caller that did not exist. Both times a `grep` would
have sufficed, and both times the wrong statement stood in the repository first.

### D24. The probe belongs to the server ✅ — and two tests that checked nothing

The last point at section 8.5: presence from another server. For available and
unavailable presence `RouteToAsync` already does the right thing — to a bare JID
all resources (8.5.2.1.2), to a full JID the matching one (8.5.3.1), otherwise
silently into the void (8.5.1 and 8.5.3.2.2). The error sat elsewhere: **at the
probe.**

All four sections refer for `type='probe'` to section 4.3: the server answers it
itself. Coming from the far side it went into the routing and landed at the client
— that one got to see a stanza that is not meant for it, and the asking far side
never got an answer. For a local client the probe has always been answered; the
same asymmetry as at message (D15) and IQ (D16), and the last of its kind.

**And the counter-direction was just as broken, which I did not know beforehand.**
The local probe branch took hold for *every* target, found no account for a foreign
address and returned — a probe to a contact on another server therefore never left
this server. Section 4.3.1 lets the server of the user send the probe out; now it
does that.

That came out only because a test failed that I held to be right.

**Two tests passed without checking what their name says — and both for the same
reason.** My new test waited for Alice to see Bob's state after she has sent a
probe. It passed even before the implementation existed. The reason is a race: Bob's
*first* presence is processed while the test sets the roster entry. Does it already
find it there, then it goes to Alice over the ordinary distribution — and the test
sees Bob's state without a probe ever having been answered. It now waits first for
Bob's first presence to be processed and sets the roster afterwards.

The same race sat in the **existing** local probe test from the S times:
`atBobs.Clear()` clears away what the login brings along — arrives it late, it
counts as an answer to the probe. It too would pass at a server that does not
answer probes at all. It now waits first for the delivery of the login and empties
afterwards.

Six mutations, all struck down — two of them only after these two corrections of
tests.

**And a self-correction that belongs here:** on the way there I suspected the
mutation script, because the same mutation was reported once as struck down and
once as surviving, and imputed a timestamp error to it. That was wrong — the
fluctuation came out of the race in the test. A tool that answers differently twice
is an obvious suspect; obvious is not the same as guilty, and the measurement
cleared it up, not the supposition.

Not fixed and noted: a probe to an unknown account stays unanswered. Section 8.5.1
leaves `<unsubscribed/>` and silence free; silence does not betray whether the
account exists, and at that it stays.

### D25. Neither question nor answer ✅ — section 8.2.3, rule 2

The point from D16: an IQ stanza without a `type` or with a value other than `get`,
`set`, `result`, `error` gets `<bad-request/>`. The actual content of the rule sits
in its subordinate clause — it obliges "the recipient **or an intermediate
router**". At every other stanza a server may hand through and let the recipient
judge; here not. The reason lies in the nature of IQ: a question-answer pair hangs
on `type` and `id`, and what carries none of the four values is neither question
nor answer. Does everybody hand it on, then it wanders through the network, and the
sender never learns what became of it.

**The stock was wrong differently in three roles, and only one of them was
silence.** Directed at the server address the stanza fell out at the back of
`HandleIqAsync`. To a foreign domain it went out — the role of the router,
unchecked. And to a local recipient it was **delivered**: `DeliverIqLocallyAsync`
asked only whether the type is `result` or `error` and treated everything else as a
request. The recipient thereby got something put before them that they would have
to answer under rule 3 and to which no answer fits. That was the worst of the three
cases and at the same time the one that looked the most orderly.

The check therefore stands right at the front at both entrances — in `HandleIqAsync`
before the delivery switch, in `AcceptFromRemoteAsync` before all delivery branches.
A test holds exactly this place fast:
`AnIqToTheServerItselfWithoutAType_IsRefused` would not pass if the check sat in the
delivery way, for what goes to the server itself never comes past there.

**And the client has the same rule in the other role.** It is "the recipient", and
it did nothing at all: the assignment to an open question takes only `result` and
`error`, the fallback at the end asks for `get` or `set` — a fifth value fell
through silently. Against this server something like that would never arrive at it;
against a foreign implementation without rule 2 very well.

The four values therefore stand **once** in the house, in `Jabber/Common/IqTypes.cs`.
Two enumerations could run apart, and the effect would be silent: a value the one
side knows and the other does not would get through or not depending on the way.

**Two decisions that are no formalities.**

The refusal goes out **without an `id`** as well and then carries none. That is
deliberately different from `RespondUnhandledIq`, which keeps silent without an
`id`, and the difference lies in the content: a `<service-unavailable/>` answers a
question, and an answer without an `id` can be assigned to none — it is of use to
nobody. `<bad-request/>` says something about the stanza itself, namely that its
form is not right, and the sender can use that without an assignment as well; all
the more as the missing `id` belongs to it itself under rule 1. An empty `id=''`
would be the worst outcome — it belongs to no question and would look as though it
belonged to one.

The sender is **this server**, not the intended recipient. `<service-unavailable/>`
answers in the name of the recipient, because the server has answered for them
there; here it did not accept the stanza in the first place. A recipient as sender
would claim that somebody had looked in.

**A comment became wrong through the change, and that is the D21 lesson in its more
harmless form.** In `DeliverIqLocallyAsync` there stood "or an unknown value that
this way treats like a request, because an answer is of more use than silence". That
was right as long as there was no check before it, and with it it describes a case
that does not arrive there any more. Unlike in D21 the reason was not already wrong
at the writing — it has become so. A comment ages with the code under it, and at
changing it belongs read along.

Seventeen mutations — one each for each of the four values, the check at each of
the three entrances, the answer itself, the two attributes and the type of error on
both sides.

**Three addenda out of the tool, all on the same theme — a measurement that does not
measure what it gives out that it measures.**

The reset check of the mutation script checked against `HEAD`. For a **new, not yet
tracked** file `git diff` never shows anything, and the check therefore reported
"CHECK" even after a clean reset — of all things at the one file this commit newly
creates. It now compares the hash against the backup, and that is the question it is
about: does what stood there before the mutation stand there again?

And the second mutation ran 35 minutes and had to be broken off. Falls `set` out of
the list, then the resource binding stays unanswered — and `ConnectAsync` waits for
it **without a deadline of its own**. A hanging run is no result: it does not say
whether the mutation survived, but only that nobody answers any more. The affected
runs now get `--blame-hang`, which makes a failure out of it. That a client waits
for the binding without a deadline stands under "Later" — here it came out only
because a mutation produced the case a test never produces.

And the third, the worst: after I had shot down the hanging run, a `testhost`
stayed behind and **locked the test DLL**. The next `dotnet test` thereby failed not
in the run but in the *build* already (MSB3027) — and the script filtered the output
for "Error:" and "Passed!", found nothing and wrote nothing. Six mutations thereby
looked as though they were settled and were not measured at all. It came out only
because a line without a verdict stood beside lines with a verdict.

Two changes out of that, and the first is the more important: finds the script no
summary, then it gives out the raw output instead of keeping silent. **A run without
a verdict may not look like a passed one.** And before every run it clears away
`testhost` processes left over.

The six have been repeated. All seventeen mutations are struck down.

**And the fourth addendum is the most instructive, because it was no error of the
tool but mine.** One mutation removes `result` from the list. I narrowed its run to
**a single test** — out of caution against a hanger like at `set`. Result: passed,
21 seconds. The mutant had survived.

Only the caution did not hold. `set` hangs because the **server** refuses the
binding; `result` concerns at the client only the receiving path, and the building
of the connection runs past it — which the 21 seconds themselves have proved. The
narrowing was therefore not only unnecessary, it had removed exactly the test that
strikes the mutation down: `TheFourKnownTypes_ReachTheResource` with the value
`result`. With the full filter it falls with five errors.

With that a *surviving* mutant has got a fifth meaning that did not yet appear in
D14 to D24: **the run did not execute the test that strikes it down.** The four
known meanings — a missing check, superfluous code, a test with an order that does
not occur, a wrong reason — all presuppose that what was to be measured was
measured. A narrowed filter violates exactly this precondition, and it does it
silently: the run reports "passed", not "not checked".

The price for the honesty was high here: the full run needed 18 minutes, because
with `result` refused almost every test runs into its waiting time. It was worth it.
A shortcut that changes the answer is no shortcut.

### D26. The switch guessed ✅ — a name is no prefix

The point from D25, and it was bigger than its occasion. The switch for incoming
frames compared prefixes: `StartsWith("<iq")` hits `<iqbogus/>` as well,
`StartsWith("<presence")` `<presence-probe/>` as well, `StartsWith("<open")`
`<opencast/>` as well.

**It came out at the most harmless of the three cases.** In D25 the server began to
answer an IQ stanza with an unusable type — and thereby answered an `<iqbogus/>` as
well, that is, an element that is no IQ stanza at all. The negligence was there
just the same before, only it did nothing visible. A check that begins to answer
makes the switch before it observable for the first time.

The actual damage lay elsewhere: **a `<presence-probe/>` ran into the presence
handling and counted there as presence.** That reads a missing `type` as "is
there" — a human was reported to their contacts as online because their element
happens to begin with the same eight characters. A statement about a human, derived
from a comparison of strings. And an `<opencast/>` counted as the opening of a
stream.

**The knowledge was in the house and lay at the wrong place.**
`StreamManagementManager.IsCountableStanza` has always read the element name
completely, together with the handling of the namespace prefix — it answers only a
different question (does the frame count for XEP-0198?) and was therefore never at
the disposal of the switch. The reader now stands as `StanzaElement` in
`Jabber/Common/`, and `IsCountableStanza` calls it.

One place stays deliberately independent: `XMPPSession.IsStanza`. There the note has
stood for a long time that the server side is **deliberately** implemented
independently of the client — used both the same helper function, then the tests
that hold the two counters against each other would check both sides with the same
logic, and a shared error of thought would stay undiscovered. The note holds, the
comparison of prefixes did not: `<iqbogus/>` counted along on the server side and
not at the client. Of all things the two counters that have to run alike would have
run apart. It now reads the name over a regular expression — a different way than
over there, the same answer — and a new test holds both at the same answer without
forcing them onto the same way.

**And what the switch does not know now ends the stream** — RFC 6120, section
4.9.3.24: "a first-level child of the stream that is not supported by the server".
Until now such a frame fell out silently at the back, and that was the convenient
answer and the poorer one: whoever sends something this server does not know
otherwise waits for an answer that never comes.

**Exactly this strictness killed a test, and the case is the most interesting of
the point.** `SendLockTests` sends 200 frames with 40 kB each, to measure the send
lock of the client and the integrity of the frames. As a payload an invented `<p/>`
served — **because** it is unknown and the server does nothing with it. The thought
was right: the frame is to be without consequence so that the test measures what it
wants to measure. The way there no longer carried, for "unknown" has not been
without consequence since this point: the first of the 200 frames broke the
connection for the remaining 199.

Without consequence is now achieved differently — an `iq` of type `result` without
a recipient, that is, an answer to the server about nothing. Rule 4 from section
8.2.3 forbids answering it; it is accepted, recorded and dropped. The same
consequencelessness, with an element that exists in the protocol.

At the rebuilding something else came out that the old frame had covered up: the
client sets the namespace `jabber:client` on every **stanza** (RFC 7395, section
3.3.3). The `<p/>` never got it, because it is no stanza — the new frame therefore
arrives differently than it was sent off. The test therefore no longer lays down the
order of the attributes, but it does lay down the frame as a whole, and that is
exactly its question.

**Not changed was the S2S stream.** It gets the same reading of the element name,
but not the new finality. The difference is no convenience but a question of
knowledge: on the client stream both sides speak the same, there a foreign
implementation stands opposite, and what Prosody or ejabberd otherwise send is **not
surveyed**. To break a stream off because one does not know an element would be a
bet against them. That stands under "Later" — to be measured, not to be supposed.

Incidentally a branching falls away there: `<stream:features/>` and `<features/>`
were two branches and are one element; which prefix is bound to the streams
namespace is up to the server (section 4.8.1).

**And once again the theme of D25, this time at its coarsest.** One mutation hung —
without `iq` there is no resource binding, and the client waits without a deadline
of its own (the same point as in D25, for the second time). I shot the `testhost`
processes down. That ends the running `dotnet test`, **not the script above it**:
the old pass ran on with the next mutation while the new one was already mutating.
Two scripts wrote the same files, and the numbers went visibly apart — 14 tests
here, 20 there, for the same question.

The comparison of hashes against the backup afterwards found a file that still
carried a mutation. **Exactly for that it is there**, and it was that which saved
the tree from a commit with an applied mutation — not my attention.

The lesson is not "pay better attention", but: whoever shoots a process down has to
know who its parent is. To end a child process looks like a breaking off and is only
an interruption — the order above it runs on, and from then on nobody measures any
more what they believe they are measuring.

Sixteen mutations, all struck down — ten at the reader, six at the switch and at the
two counters. The ten at the reader run without a net and need less than a minute
together; the switch costs its time, because it demands a server. Suite: 685 tests,
0 errors, 7 skipped, against Prosody and ejabberd.

### D27. Measure first, then become strict ✅

The point from D26, and it was noted expressly as a **measurement** and not as a
change: the S2S stream left an unknown element lying while the client connection has
refused it with `<unsupported-stanza-type/>` since D26. The reason for the
hesitation stood with it — on the client stream both sides speak the same, on the
S2S stream a foreign implementation stands opposite, and what Prosody and ejabberd
otherwise send there was not surveyed. To break a stream off because one does not
know an element would have been a bet.

**So first the feeler.** At the place at which a frame falls through all branches
came a recording with a deadline — every unknown frame with direction and domain
into a file. Then the full run against both far sides.

Result: **not a single frame.** 685 tests, dialback, SASL EXTERNAL, bidi, stream
management, TCP and WebSocket — nothing fell through.

**Two things made this measurement usable in the first place, and both would have
been easy to pass over.**

The first attempt ran only against Prosody: ejabberd had fallen away in between,
and 15 instead of 7 skipped tests betrayed it. Without the known baseline "found
nothing" would have looked like a result and would have been half the measurement.
Likewise the direction: the incoming tests run only **inside** WSL, and exactly
there the foreign server dials and speaks first. They have been made up for singly.

And then the question that would have made the rest worthless: **does the feeler
respond at all?** Across the whole suite it did not set off a single time — that is
exactly the picture a broken feeler gives as well. Shown it was only by the new
test: it feeds three unknown elements in, and the feeler recorded all three. A proof
about an absence is worth only as much as the proof that the presence would have
been visible.

With that the strictness is shown instead of supposed, and the S2S stream now holds
the same rule as the client connection. The full run against both far sides is at
the same time the standing counter-check: does one of them send something unknown
after all, then the stream dies and the federation tests fall.

**One line from D26 reached too far in doing so.** There *every* frame ended the
stream that the switch could not assign — an empty one as well. Section 4.9.3.24
speaks however of "a first-level child of the stream that is not supported", and an
empty frame is no child that is not supported; it is no child. Over TCP that does
not come out, because `SkipProlog` in the splitter swallows whitespace, XML
declarations and comments anyway — and whitespace as a keepalive is expressly
allowed on a stream (section 4.6.1). Over WebSocket every frame is handed through,
and there an empty frame would have cost the connection. Both ways now
distinguish.

Five mutations, all struck down. Three of them broke off at first, and the breaking
off was a find: `S2SStream.cs` has **LF** line endings, the repository is mixed, and
a multi-line search pattern therefore fitted only by chance. The mutation script now
tries both variants — and keeps the encoding it found at the writing back, instead
of silently giving an LF file a BOM. At least this failure was loud; the three
silent ones from D25 were dearer.

### D28. An abort is no offence ✅ — section 6.4.4

The point from D26: an `<abort/>` out of the SASL negotiation got a stream error
since D26. Word for word that was not wrong — the server did not support the
element, and section 4.9.3.24 fits every element it does not know. It was the
poorer of two answers.

**The difference is no subtlety.** The abort is an *intended* step of the
negotiation, no offence against the protocol: section 6.4.4 provides for it
expressly and demands `<failure><aborted/></failure>`. Whoever answers it with the
end of the stream forces the client to a new connection for something the RFC
provides for within the existing one.

The half SCRAM exchange is discarded in doing so, and that is the actual content
of an abort. Would it stay lying, it could be carried to the end with a
`<response/>` pushed in later — the abort would then be a polite formula and no
statement. A test of its own holds that fast.

**The S2S stream had the same gap, and it is my own from D27.** Before the
strictness an `<abort/>` stayed lying there, after it, it ended the stream. The
same answer has been drawn along — with one difference: there is nothing to
discard, because SASL EXTERNAL is a single move and knows no half exchange. And
whoever has dialled themselves answers no abort; they would be the one who sends
it.

**The lesson belongs to D26 and D27 and closes them:** whoever makes a switch
strict inherits every answer it does not yet know. Before, the unknown fell out
silently at the back, and every missing answer was a gap without consequences;
afterwards every missing answer is an ended stream. The strictness was right — but
it turns omissions into damage, and the list of what is still missing belongs
worked through from then on and not merely kept.

Checked over a raw `ClientWebSocket` after the model from
`WebSocketFederationTests`: the abort belongs **in the middle** of the
negotiation, and there the real client holds its own conversation. Only by hand
can a half-begun SCRAM exchange be produced at all.

Five mutations, all struck down — two of them only after a correction to the
tests.

The one was a gap: for the counter-direction — an initiator that gets an abort —
there was no test. Instead of noting it as a known survivor, the test is added.

**The other is the more instructive, and it is again the trap from D20 and D24.**
The mutation lets the half SCRAM exchange stand after the abort — and my test for
it passed all the same. It pushed a **nonsensical** `<response/>` in after the
abort and checked for `not-authorized`. Only a nonsensical answer yields
`not-authorized` whether the exchange was discarded or not: both worlds give the
same answer, and the test checked nothing.

Only an answer that **would get through** separates the cases. It is now built
with the real `SCRAMAuthenticator` of the client — with it the exchange left lying
led to `<success/>`, with a discarded one to a refusal. The test has since also
checked that **no** `<success/>` comes, and that is the half it is actually about.

The pattern thereby repeats itself for the third time, and it is always the same:
a test produces a situation in which the right and the wrong version answer the
same. It then looks like a proof and is none. The counter-check for it is cheap
and belongs to the habit — **which answer would the server give without this
line?** Is it the same, then the test does not check the line.

### D29. A known namespace does not make the element known ✅

The last place in the house at which a frame still fell out silently at the back:
the branch for XEP-0198 checked the **namespace** and dropped everything in it
that it did not know.

Section 4.9.3.24 names both expressly — "because the receiving entity does not
understand the namespace **or** because the receiving entity does not understand
the element name for the applicable namespace". The second half-sentence is
exactly this case, and it was the only one that still stood open.

**The more interesting of the two checked cases is not the invented element but
`<enabled/>`.** That is a *real* element from XEP-0198 — only the server sends it
to the client and not the other way round. Known does not mean "known in this
direction", and a branch that looks only at the namespace cannot make this
difference at all.

Implemented it is as a return value instead of as a second check: the branch now
says whether it was responsible, and what it does not know falls further down and
gets the same answer as every other unknown element. A second list of the known
names beside the first would have been the obvious solution and the poorer one —
two enumerations that can run apart, for a question the branch answers already
anyway.

Six mutations, all struck down — one each for each of the four branches, the
switch itself and the fallback at the end. One of them only after an added test,
and that is the actual find of this point.

**The `<a/>` branch was reached by no test.** The mutation declared it not
responsible — with which the acknowledgement of the client would have ended the
stream since this change —, and not a single test fell over it. Over a real
connection a client has never sent an `<a/>` to the server: checked was only the
counter for itself, in `StanzaCountingTests`, never its way through the server.

**The gap is older than the line that made it visible.** The branch gave nothing
back before; whether it ran was not to be seen from outside. Only the return value
made it observable — and a mutation on it could come out in the first place. A
branch whose effect nobody observes looks like one nobody needs.

That is the same pattern as in D26, only the other way round: there a new answer
made an old negligence visible, here a new return value makes an old gap in the
tests visible. **Observability is no side effect of a change, but sometimes its
greater part.**

**And the point from D25 has struck for the fourth time today.** Every mutation
that breaks the negotiation — `set` out of the list of types (D25), `iq` out of
the switch (D26), `<abort/>` without an answer, `<enable/>` as unhandled (here) —
lets the run **hang** instead of fail: `XMPPConnection.ConnectAsync` waits without
a deadline of its own for an answer that never comes. Four times the same finding
from four different directions is no coincidence any more, but a property.

The handling of it is practised by now and has itself cost two lessons:
`--blame-hang` makes a failure out of the hanger, and **the filter stays unchanged
in doing so** — a narrowing made a surviving mutant out of a struck-down one in
D25. Shot down is the script and not the test process; in D26 the old pass would
otherwise have run on beside the new one. At the breaking off here the file again
carried a mutation, and found it — for the second time — the comparison of hashes
against the backup and not my attention.

With that the series D26 to D29 is closed: first the switch guessed (D26), then it
became strict (D26, D27), then came the answers it owed through the strictness
(D28, D29). **The arc is the actual lesson.** A negligence that does nothing costs
nothing — until a tightening beside it turns it into damage. Whoever tightens
thereby takes on everything as well that was missing without consequence before.

### D30. Silence does not arrive ✅ — and my note was wrong

The point that has struck five times today: every mutation that breaks the
negotiation let the run **hang** instead of fail. Five times the same finding from
five directions is no observation any more, but a property.

**And the first act was to refute my own note.** It read since D25:
"`ConnectAsync` waits without a deadline of its own for the answer to the resource
binding". The binding does very well have a deadline — `SendIqAsync` has always
set it, ten seconds. Without a deadline were the **reading steps** before it:
stream header, features and every SASL round go over `ReceiveStanzaAsync`, and
that waited on the token of the caller alone.

The same lesson as in D19 and D23, this time at a diagnosis instead of at a list:
a note written out of one's head is no stocktaking. Had I believed it, I would have
put a deadline at a place that has one already, and kept the error.

**What a failure does not produce is silence.** An error arrives, a closed socket
arrives — both bring the negotiation to a conclusion. Silence does not arrive.
This is why the case could be reproduced with none of the existing test switches,
and this is why there is now `XMPPServer.AnswerStreamOpen`: a far side that accepts
the connection and then says nothing more. No invented case — a server behind a
state table that has forgotten the way back behaves exactly like that, and it is
the most unpleasant outcome of all, because the caller never learns that something
is not right.

The deadline holds for the **step** and not for the single reading: a frame that
arrives in pieces may not take longer together than one in one piece. And it names
what was waited for — "for the stream header", "for the SCRAM challenge". An
expired deadline without this information only shifts the search: the caller then
knows that something did not come, but not what. On exactly that I have lost time
several times today.

Four mutations, all struck down — the deadline itself, both halves of the message
and the new test switch. One broke off at first because **PowerShell 5.1 reads a
script without a BOM in the ANSI code page** and the "ü" in the search pattern
arrived mangled. The mutation scripts now carry a BOM. At least this failure was
loud; the silent ones from D25 were dearer.

**A second error of mine sat in my own test.** It expected an exception out of
`ConnectAsync` at first — that does not come, because `ConnectInternalAsync`
catches every error of connecting and reports over `OnError` and the state. That is
the build of the house and was never the defect: the defect was that the call **did
not come back at all**. Checked is now the returning and the report. Whether a
silently returning `ConnectAsync` is a good interface is another question, concerns
every caller and stands under "Later".

### D31. A call that says nothing ✅

The point from D30, and it was noted expressly as a **decision of design** and not
as an error: `ConnectAsync` returned silently at a failed setup. The error went to
`OnError` and to the state — whoever had subscribed to nothing saw no difference
between succeeded and failed and went on working on a connection that does not
exist.

The same evil as in D30, one level higher: **there no answer came at all, here
comes one that says nothing.**

A return value would not have fixed it. One can be ignored, and an ignored return
value is silence again — exactly the property it is about. So the call throws.

**Thrown is the original error**, not a shell around it: a wrong password stays an
`AuthenticationException`, a timeout an `XMPPProtocolException`, and the caller
distinguishes them without reading in a message. The stack stays the one of the
error and not the one of this place.

**And only the express call throws.** The attempt at reconnecting in the background
runs through the same `ConnectInternalAsync`, but has no caller it could owe
anything to; it still reports over events. This is why the decision stands in
`ConnectAsync` and not where the error arises — the difference is not the type of
the error, but whether somebody is waiting for an answer.

**The price was measurable, and it is the actual yield.** Eleven tests fell, and it
was exactly the eleven that check an expected failure: wrong password, unknown
account, falsified server signature, refused certificate, refused binding,
protection against downgrade. All eleven stood on a mere `await` and the assurances
after it — which was possible only because the call kept silent.

They now run over a common helper, `FailingConnectAsync`, that makes the
expectation express: **here it has to fail.** With that the eleven check one
assurance more than before — that the failure arrives at the caller at all. The
radius of a change of design is seldom only effort; here it was the list of the
places that lived off the silent returning.

Five mutations, four struck down. The fifth is a **named exception**: the resetting
of `_lastConnectError` at the beginning is unobservable today. The field is read
only when the state is not `Connected` — and there leads no way there that would
not have run through one of the two `catch` before that set it freshly. The line
stays standing all the same: it prevents a future path that fails without a `catch`
from throwing an error from the day before yesterday. A precaution, no effect —
like the shortcut over the empty offline store from D14.

### D32. The failure without a name had one ✅

The open point from D29: one full run reported **one** failure, the next identical
run was green, and the name sat in the output that was thrown away.

Find it again could not be done — repeat it could. Three full runs under the
conditions of back then (ejabberd gone, 16 skipped), this time recorded completely.
The first run had it:

```
Fehler AnAckFromTheClient_IsProcessedAndClearsTheQueue
  Expected: less than 2
  But was:  3
```

**It was my own test from D29** — the one that closed the gap in the `<a/>` branch.
It had stood in the tree for a day, and the unexplained failure came in the same
pass; the suspicion was therefore obvious and was nevertheless only a suspicion
until the recording named it.

**The error is an error of measurement and no race in the usual sense.** The test
checked: "after the acknowledgement fewer stanzas are open than before". An
acknowledgement however says nothing about a *number*. It says: **everything up to
this sequence number is settled.** What comes in afterwards — Bob's presence, a
few milliseconds later — lets the queue grow again, and the number rises although
the acknowledgement did exactly the right thing.

Checked is now the sequence number: no open stanza with `Seq <= h`. With that
whatever wants may arrive after the acknowledgement.

**And the counter-check was the more important part.** A de-flaked test easily
becomes one that checks nothing any more — the most convenient way to get rid of a
flaky candidate is to take its assurance away from it. This is why the mutation
from D29 (`<a/>` counts as unhandled) ran once more against the new version: it
still falls. De-flaked, not defused.

**The confirming runs then showed a second, different flaky candidate** — and this
time the recording lay ready at once: `AFailureWhileHandlingAFrame_IsReported`
reported

```
Expected: String containing "ausloeser"
But was:  "<presence xmlns='jabber:client'><c xmlns='...caps' .../></presence>"
```

The same error of measurement in a different shape. The test throws the switch for
failure and sends a frame; taken it then had the **first** report at all — and that
was occasionally the automatic login presence of the client, which was still on its
way when the switch was thrown. What is reported first is decided by the passing of
time; what the test wants to know is another question. Sought is now the report
**about our own frame**.

Both times the same counter-check: a de-flaked test easily becomes one that checks
nothing any more, and the most convenient way to get rid of a flaky one is to take
its assurance away from it. This is why against every new version the mutation ran
that it is to hold — `<a/>` counts as unhandled (D29) and the frame is not reported
along (D18). Both still fall.

Two things about the way of working, both my own fault: I changed the test file
**while** the second hunting run was going — its result was thereby worthless, and
I broke the hunt off instead of using it. That is the same negligence as in D26,
only without damage, because this time it came out at once. And the find itself
hangs solely on full runs going completely into a file since D29: **a failure
without a name is one that cannot be found again** — the rule that arose out of the
case has solved the case.

**And a number that gives pause:** in seven full runs on this evening two different
tests fell once each. Both were errors of measurement in tests I wrote myself, both
arose through something concurrent — a presence — getting between measuring and
checking. The suspicion is obvious that they are not the last; the hunt therefore
stays a repeatable tool and no one-off action.

### D33. A supposition that did not hold ✅

The last open flaky candidate, from D16: `TheStreamSurvivesABrokenConnection`
against a foreign server failed in one of four full runs with a timeout, on its own
however green four out of four times. The note named a suspicion — "15 seconds for
reconnecting together with resumption are tight under the load of the full run with
exponential backoff" — and the express obligation to clear up **before** a change
of the waiting time whether the backoff really slows things down.

**Cleared up is now that the suspicion does not hold.** Twenty targeted passes,
forty executions against both far sides, every single one between **519 and 669
milliseconds** — a distribution without any outlier, at a deadline of 15 seconds.
That is about twenty-five-fold air and no tight budget. The deadline therefore stays
unchanged; to raise it would have feigned a finding that does not exist.

Repeat the failure could not be done — not in the seven full runs from D32 either.
Possible is that D30 removed it along the way: before D30 a reading step of the
negotiation could hang **without a bound**, and an attempt at reconnecting that got
stuck there would have yielded exactly this picture — deadline expired, no progress.
That is an explanation that fits the symptom, and no proof; it stands here as what
it is.

**What remains is the precaution, and that is the actual yield.** At the failing the
message until now said only "timeout at the waiting for: the resumed stream" —
nothing about how far the client had got. On exactly that the case in D16 failed.
The counter now records the history: every change of state and every reported error.
Forced and reproduced it looks like this:

```
The stream was not resumed within 15 seconds.
History: Connected->Disconnected
```

— and one sees at once that the client did not even try. At a real incident the
whole chain together with errors would stand there.

**A failure that explains itself costs writing work once; one that does not costs
an investigation every time.** In D29 that cost me one lost diagnosis, in D16 one
that stayed open for sixteen points.

Cleared up by the way: at the adding of the `using` I had written a CRLF into an LF
file — exactly the mixing I had checked for in D26 and had this time produced
myself. It came out because the search pattern for the counter-check did not fit;
the file is thoroughly LF again.

### D34. A factory that cannot build anything ✅

`XMPPConnection.CreateTcp` created a `tcp://` URI that `ClientWebSocket` refuses.
The note had stood for a long time and left two ways open: implement it really or
remove it.

**The stocktaking prepared the decision, did not replace it.** The method has **zero
callers** — not in the tests, not in `Program.cs`, nowhere. It is public surface that
demonstrably does not work, and its own comment said that always: "NOT functional".

The extent of the alternative was likewise to be measured: the client touches the
WebSocket directly at **nine** places — connecting, sending, the two receiving paths,
breaking off. A real TCP transport therefore demands an abstraction of the
transport, to that STARTTLS on the client side and the TCP framing. The building
blocks exist (`XmlStreamSplitter`, STARTTLS), but on the S2S side and shaped for
`jabber:server`. That is an undertaking of its own and no repair.

Removed. **A public method that cannot work is worse than none** — it looks like an
offer, costs the caller an attempt and delivers an object that fails at the first
use. As long as nobody calls it, removing it is the cheapest honest step.

The TCP transport stays standing under "Later", now with the measured extent and
the goal of the check: Prosody listens on 127.0.0.1:5222, so a real transport would
be provable against a foreign far side.

**Without a mutation test, and that is no omission here.** No line of behaviour is
added that one could turn round; the check of a removal is the question whether
somebody used it, and that the compiler and the full run answer. Both say no.

### D35. Numbers never say what is missing ✅

At the check run to D34 a third flaky candidate came out —
`NonzasDoNotAdvanceTheCount` against Prosody, one failure in one full run:

```
Wir haben Nonzas mitgezählt.  Expected: 6  But was: 8
```

Two outgoing stanzas more than the test has sent. **Which two, the number does not
say** — and with that I stood before the same dead end as in D16 and D29.

An obvious explanation is checked and **refuted**: the test sends to itself, so the
messages come back, and the suspicion lay on an automatic answer of the client. That
however demands a `<request/>` (XEP-0184) or a `<markable/>` (XEP-0333) in the
frame, and the test messages carry only a `<body>`. They set nothing off. A
suspicion that can be refuted in five minutes is the cheapest way of getting rid of
it.

Reproduce it could not be done: twenty executions against both far sides, all green,
with a very narrow spread. Exactly the situation from D33 — and therefore the same
answer. The test now records **what actually goes out** and attaches it to the
message. At the next incident the two supernumerary stanzas stand there in plain
text, instead of only a number remaining again.

With that it is three times the same pattern in one session: D16, D29 and now here.
**An assurance about a number says that something is not right, and never what.**
Where the object is cheap to record along — the history, the frame, the recording —
it belongs in the message, and before the first failure comes and not after it.

### D36. The information does not hang on who asks ✅

The point from D16: an IQ request from a far side to our **own server address** —
ping, disco#info — stayed unanswered although RFC 6120, section 8.2.3, rule 3
demands an answer. It went into the routing, found no session there for the domain
and disappeared.

**The reason for the gap was the build, not the knowledge.** The answers existed
long since — they stood in the middle of `HandleIqAsync` and wrote directly into a
client session. With that they were bound to a client, and a far side has none.

So separated what is different: `AnswerAboutSelf` **builds** the answer and does not
send it. The local client gets it over its session, the far side over `RouteToAsync`
— **the way back is the only difference.** What this server can do is the same for
both, and to write it down twice would mean keeping two pieces of information about
the same thing that can run apart.

**What has not wandered along is the actual work at this point.** Binding, legacy
session, carbons and the roster likewise stand in `HandleIqAsync` — but they change
the state of *one session* or belong to an account. They stay where they are, and
thereby unreachable for a far side: a foreign server that asks after our roster gets
`<service-unavailable/>` like for every other unknown request. The dividing line
does not run between "answerable" and "not answerable", but between **information
about the server** and **state of a session**.

The fallback wanders along: what the server does not know gets an error from the far
side as well instead of silence. Rule 3 knows no third possibility, and silence lets
the one asking wait into their timeout without ever learning whether the question
arrived at all.

And rule 4 still holds: on a `result` or `error` to the server address nothing
follows. A test of its own holds that fast — without it the next step would be a
server that answers every stanza to its address, and two of them would push reports
back and forth to each other.

**A test from D16 predicted this change and had to give way to it.**
`AnIqToTheServersOwnAddress_IsNotClaimedByTheUserPath` held fast that the request
stays unanswered and called that expressly "an open place and no intention". Its
actual statement remains: the delivery way for users may not touch the server
address — it answered everything with `<service-unavailable/>`, so a ping as well. A
`result` it cannot produce at all, and exactly by that the confusion can be
recognised. The test now checks the `result` instead of the silence.

Six mutations, all struck down — one of them only at the second attempt, and the
reason is **for the second time** the same as in D25.

The mutation takes the information about itself away from the local client. Over my
filter — the four fixtures that have to do with this point — **it survived**: that a
client pings the server and gets information stands in other fixtures, and those
were not among them. Over the whole suite it falls with six errors.

The error is not to choose the filter narrow — that saves real time —, but to
believe a **surviving** mutant without checking the filter. A struck-down mutant is
struck down with a narrow filter too; a surviving one says something only when the
tests that could strike it down have run at all. That belongs to the fifth meaning
from D25 and is its practical form: **at every survivor suspect the filter first,
not the test.**

---

### D37. A proposal that advises against itself ⛔ — XEP-0013 falls away

XEP-0013 ("Flexible Offline Message Retrieval") stood next as a point. It is **not
implemented**, and the reason stands in the document itself: the XSF carries it as
**Deprecated** — version 1.3, state 2021-05-04, with the sentence "Implementation of
the protocol described herein is not recommended."

It would have brought the other half of the store from D14. Today the server decides
when the kept messages come: at the next non-negative available presence, all at
once, and with the giving out the store is empty (`TakeOfflineMessages`). XEP-0013
would have given this decision to the client — look in before fetching, read or
throw away single messages on purpose, leave the rest lying.

The price would not have been the listing. `OfflineMessage` today carries `Stanza`
and `StoredAt`, **no identifier** — XEP-0013 addresses every kept message over a
`node` attribute that has to stay the same across a restart. That would have covered
the record, the store in `XMPPAccount` and the persistence in `FileAccountStore`. The
expensive part lies elsewhere however: a client that manages the store itself may not
get it sent at the same time. The automatic handing in later would therefore have had
to become switchable, depending on whether the client has reported before its first
presence. That is a second state in the way of logging in, at exactly the place D14
hangs on.

To do this rebuilding for a document that advises against its implementation would be
the wrong way round: the effort would arise, and what would remain is a protocol no
new client will speak any more.

**A successor XEP-0013 does not name.** It refers only to "the protocol that
supersedes this one (if any)". In practice XEP-0313 (Message Archive Management)
takes over the targeted reading up — but only the one half, and with a different
term: an archive is no store. It also contains what was delivered, and it does not
empty itself through the reading. The second half — "do not send me everything at the
logging in" — does not stand there. Whoever wants it needs it in addition. Should
that ever be due, it is a point of its own and not this one.

What remains is the way from D14: RFC 6121, section 8.5.2.2.1, and XEP-0160. Both are
current, both are implemented, and both suffice for a client that simply wants to
have the messages.

A find remains as well: **that `OfflineMessage` has no identifier is no gap but a
consequence.** As long as nobody can address a single kept message, there is nothing
to name. The identifier is missing exactly as long as it is not needed — it would be
the first line a protocol would have to change that addresses single messages.

---

### D38. A list that does not wait 🕓 — XEP-0060 becomes optional

"Later" meant two things until now: points that only lack the opportunity, and
points nobody misses. Both in one list reads like a list of debts, and the longer
it becomes, the less it says. With D37 "deliberately not implemented" came to it;
in between **"optional"** was missing: not decided against, but not due either.

XEP-0060 belongs there. The gap is real — and it is bigger than the old entry
said: `PubSubSubscribeAsync` sends the request off and enters the subscription at
once, without waiting for the answer. A refused subscription afterwards stands as
an existing one in `_subscribedNodes`, and the caller never learns it.
`OnSubscriptionResult` exists already, set off it is nowhere.

**Not due all the same, and for a reason that fits the rest of the way of
working.** This client uses PubSub nowhere itself; the members concerned already
stand in the README as unused API surface. A correlation no caller fetches could
only be checked against an invented course of events — and a test that invents its
own use case checks the invention. That is the same reason the XEP-0160 rule from
D14 stands under "Later" instead of as done.

An optional list is the place where things are forgotten in peace. This is why the
way back stands with it: **as soon as PubSub has a use case** — a subscription
against a real PubSub component at which promise and refusal can be told apart —,
the point wanders back to "Later". Not the time fetches it back, but the need.

---

### D39. We demanded what we did not give ourselves ✅ — section 3.2

XEP-0030, section 3.2: "If the request included a 'node' attribute, the response
MUST mirror the specified 'node' attribute to ensure coherence between the request
and the response." XEP-0115, section 6.2 says the same for the caps case and names
the value: `node#ver`.

**The gap was an asymmetry, no ignorance.** `EntityCapsManager` has always asked
with `node#ver` and lays the answer down under exactly this key.
`DiscoManager.RespondInfoAsync` could even set the `node` — the only caller passed
none and did not even read the attribute of the request. We therefore demanded of
every far side what we ourselves never delivered.

Nothing looked broken in doing so, and that is the treacherous part: a strict far
side does not lay an answer without a `node` down under `node#ver`, asks anew at
every presence and gets the same information every time. The use of XEP-0115 falls
away without an error appearing anywhere.

**The second half was the bigger one.** A node that does not exist here got the
same full list of features as a request without a node. This side thereby claimed
**to carry every node one might think of** — `commands`, `offline`, whatever
somebody asks, it existed. Now only what designates this entity is answered: the
caps node, with and without the current `#ver`. Everything else gets
`<item-not-found/>`.

**An outdated `ver` belongs expressly to "everything else", and that is the
uncomfortable decision.** Widespread servers send the current list there as well.
That is more convenient and wrong: the one asking recomputes the announced hash
against the answer under XEP-0115, section 5.4. To an old `ver` the new list yields
a different hash — they then have the choice of holding us to be a forger or of
giving the recomputing up. Our own `EntityCapsManager` would refuse the answer. An
error is the more honest information: **this state does not exist here any more.**

**The test server has no nodes at all**, it announces no capabilities. Every
question about a node gets an error there. In doing so a sentence came out that
claimed a distinction that did not exist: the switch `FailDiscoInfo` answered with
"This node does not exist here." — to a query that names no node, in a server that
never looked at the attribute. The sentence now stands where it holds; the switch
says what it does.

**An error too is an answer and has to say what to.** Both errors take the request
together with the `node` back with them (RFC 6120, section 8.3.1); `StanzaErrorIq`
has got a parameter for that. Without it somebody asking who queries several nodes
of the same entity learns only that *some one* is missing — and the mirroring from
section 3.2 holds for the error answer just the same.

Eight new tests, eleven mutations, ten struck down. **The survivor is a state that
does not exist:** `EntityCaps?.IsOwnNode(node) != true` against `== false` differs
only in the case "no EntityCaps", and that does not occur — `Disco` and
`EntityCaps` arise in two consecutive lines, the condition checks
`Disco is not null`. The stricter version stays standing: without a caps manager
there is no node identifier of our own, and what one does not know one cannot
confirm.

One mutation has got a test instead of being noted as a survivor. The server reads
its frames as strings — deliberately, so that it does not look at the client
through the same glasses the client looks at itself with. With that "`node=`
stands somewhere in the frame" and "the request carries a `node`" are two different
things, and the difference would have stayed unshown.
`ANodeOutsideTheQuery_DoesNotCount` puts a foreign element with a `node` beside the
request; without the anchor in the pattern this ordinary query would get an error.

**And a tool turned the work back.** `mutate.ps1` reset after every run out of a
backup folder it never filled itself — in it lay what some earlier session had put
down there. Two files thereby jumped back by a whole session; in `XMPPConnection.cs`
`CreateTcp` was there again, deleted in D34. The check of hashes obediently reported
"as before" in doing so, for it compared against exactly this old backup.

That is the same error as in D34, only one level deeper: **a measurement that does
not measure what it claims.** Only this time it was not merely blind but
destructive — the check that should have reported the damage was part of it. The
backup is now pulled at the moment of the mutation out of the file that is about to
be mutated. A backup that is older than the work is none.

**Incidental find, noted under "Later":** `LocalFeatures` announces `disco#items`,
answered it is nowhere — an incoming items query falls through as far as the
`<service-unavailable/>`. Announced and then refused is the one combination there
may not be.

---

### D40. Announced and then refused ✅ — section 4

The incidental find from D39, and it is no missing feature but a false promise:
`LocalFeatures` has always carried `http://jabber.org/protocol/disco#items`, an
items query was never answered. It fell through as far as the
`<service-unavailable/>`. A far side that believes the list of features therefore
got an error to a question we had invited it to.

**The answer is an empty list, and that is no stopgap.** "I have none" and "do not
ask me" are different pieces of information, and only the first is right: a client
has no sub-units. Whoever sends `<service-unavailable/>` instead says the second —
and whoever does not allow the question in the first place should not have
announced the feature.

`DiscoManager.LocalItems` is empty as a default and is really read; a test fills
it, otherwise "always an empty list" would be a passing solution and the list a
decoration.

**A `node` is something different here than in D39.** At disco#info it designates
the entity itself (the caps node from XEP-0115); at disco#items it is a branch in
the tree of the sub-units. This client has not a single one, so
`<item-not-found/>` — the same decision as in D39, for the same reason. The empty
list would be the wrong answer here: it would mean **"this branch exists, it is
empty"** instead of "this branch does not exist".

This is why `RespondItemsAsync` has **no** `node` parameter although its
counterpart `RespondInfoAsync` has one. It would never get a value: where a node
stands in the question, no answer is given at all. A parameter that never gets a
value looks like an ability and is none — and would promptly have been the first
survivor, because no test ever reaches it.

`RefuseUnknownNode` has got the namespace as a parameter for that: the error takes
back the request that was put. **An error that names the wrong question is worse
than one without a question** — the one asking then assigns it to the wrong query.
A mutation of its own checks exactly that.

Four tests, seven mutations, all struck down.

And one line in the README no longer held: `EntityCapsManager.GetCachedInfo` stood
under "unused and untested" while two fixtures check over it what lands in the caps
cache. Such lists age in the unpleasant direction — they claim as unchecked what is
checked by now.

---

### D41. Where to, the domain says ✅ — XEP-0156

The endpoint was wired fast: `wss://{domain}:5443/ws`, the ejabberd default. For
Prosody, for every other server and for every operator with a path of their own the
caller had to know it and pass it along. XEP-0156 is the way on which the domain
itself says where its WebSocket stands: `host-meta` under `/.well-known/`, once as
JSON (JRD), once as XML (XRD).

**Two sentences of the XEP determine the whole cut.**

The first is an order of precedence: "HTTPS queries for host-meta information MUST
be used only as a fallback after the methods specified in RFC 6120 have been
exhausted." This is why asking happens **only when the caller has named no
endpoint** — and a test of its own holds fast that the discovery then does not
start up in the first place. Without it "always look first" would be a passing
solution: expensive for everybody who knows their server, and an open door for a
foreign `host-meta` that sends them somewhere else.

The second is a rule of security, and it has two halves: "host-meta files MUST be
fetched only over HTTPS, and MUST only use connection URLs starting with 'https://'
or 'wss://'." Both belong together. Whoever fetches the information in plain text
lets every man in the middle determine where the client logs in; whoever takes a
`ws://` from a securely fetched piece of information sends user and password openly
through the network afterwards all the same. **Half a safeguard is none here.**
Both halves have a mutation of their own.

Of the permitted pair only `wss://` is left over for this client: `https://` is
BOSH (XEP-0124), which it does not speak. A BOSH link is read and passed over — not
because it would be wrong, but because an address that came back as a WebSocket
endpoint would let the building of the connection fail at something that was never
meant for it.

**The type of link decides, not the scheme.** A `host-meta` is not made for XMPP;
there stand `lrdd`, `webfinger` and whatever else the operator publishes. Whoever
checks only for `wss://` takes the first entry that happens to be encrypted — a
test of its own lays out exactly such a one.

**What is not implemented is not missing:** the DNS way over `_xmppconnect` TXT
entries stands in no current version any more — "this was insecure and has been
removed". To rebuild it would mean implementing a withdrawn recommendation.

The search runs **at most once**, across reconnections as well. The attempt at
reconnecting is a loop; one query per pass would mean waiting anew every time for
an HTTPS answer that does not exist, at a server that is just now gone. That too
stands in a test — as a count of the queries, not as a supposition.

Twelve tests, nine mutations, all struck down. **Unchecked stays the built-in
fetcher itself:** it fetches over the network, and the suite puts a function without
a network in its place — otherwise none of these tests would be repeatable. What is
checked are the addresses that are built (both `https://`, both `/.well-known/`),
and what happens with the result. The `https` bar in the fetcher itself is thereby a
second line behind a checked first and no unchecked behaviour.

**An incidental find, noted under "Later":** does the building of the connection
fail, then the exception reads "Unable to connect to the remote server" — without
the address. Until now that was bearable, for the caller had passed it along
themselves. Since this change it can come out of the `host-meta` of a foreign
domain, and then our own source no longer answers the question "where to, actually?".
The belonging test therefore checks the endpoint and not the error text — and says
in its comment why.

---

### D42. A ladder is no set ✅ — RFC 8264, section 8

Since D5 an approximation had stood here: a code point belonged to the
IdentifierClass when its Unicode category was right and it had no compatibility
decomposition. That hit the examples from RFC 7622 — and exactly for that reason it
did not come out.

**The prescription is no checklist, but an order.** RFC 8264, section 8 is a ladder
of fifteen rungs, and many code points stand on several of them. Which one takes
hold first decides the answer:

- **U+0640 (ARABIC TATWEEL)** is a modifier letter and thereby in LetterDigits —
  the list of exceptions stands before it and forbids it. It is an elongation
  stroke: insertable as often as one likes without meaning anything. Out of one
  account thereby become as many as one likes that look alike. The approximation
  let it through.
- **U+3164 (HANGUL FILLER)** is a letter (Lo) — `Default_Ignorable` stands before
  it. An invisible letter in an address.
- **U+2163 (ROMAN NUMERAL FOUR)** is Nl and thereby in OtherLetterDigits —
  HasCompat stands before it.
- **The old Hangul jamo** are letters and got through; they compose into syllables
  that exist ready-made as code points of their own. Two spellings for the same
  word, and no normalisation clears that up.

The test for it therefore checks not only the result, but names for every case
**the branch that answers it.** A test that checks only the answer would hold a
ladder with swapped rungs to be right as long as the cases do not overlap — and
here they overlap almost all.

**What .NET does not know now stands there as a table.**
`Default_Ignorable_Code_Point`, `Noncharacter_Code_Point` and
`Hangul_Syllable_Type` the runtime does not deliver. They are entered as ranges,
named with the Unicode version they come from. That is no approximation any more,
but a copy: it can grow old, but it cannot be beside the point — and where it grows
old, it says so.

**Two rules are implemented, seven not, and that is a decision.** Context-dependent
code points (CONTEXTJ/CONTEXTO) hang not on the code point but on the whole string.
A.8 and A.9 — the two rows of Arabic-Indic digits may not be mixed — get by without
Unicode properties and are implemented; they concern digits that really appear in
addresses. The others need `Joining_Type` or `Script`, and **to guess those from
block boundaries would mean reintroducing the approximation at exactly the place at
which it decides about allowing or refusing.** So refused — it concerns five
punctuation marks and two invisible characters, no letters.

The separation of the two classes gets a counter-check of its own: what a resource
part may carry (symbols, spaces) a local part may not. Without it "both take the
FreeformClass" would be a passing solution, and the difference would disappear
unnoticed.

Nine tests, thirteen mutations, all struck down. Both tables of examples from
RFC 7622 still stand and run through unchanged — the approximation hit them, the
prescription hits them too.

**The second half of the point stays open and now stands there more precisely:**
IDNA2008 for domain labels. The code point level is thereby settled, what is missing
is the label level — Punycode, bidi rule, label lengths.

---

### D43. A domain name is no string ✅ — IDNA2008

The second half of D42. The domain part was only roughly checked up to here: no
control characters, no space. Everything else got through — an underscore, a
symbol, a label with 200 characters, an `xn--` behind which nothing stands.

**The same building blocks, a different ladder.** RFC 5892, section 1 looks like
the one from RFC 8264 and answers the same question differently. Where PRECIS says
**ASCII7**, IDNA says **LDH**: hyphen, digits, small letters — and nothing else out
of ASCII. Where PRECIS catches symbols and punctuation at the end (FREE_PVAL), IDNA
ends with DISALLOWED. To that two branches that exist only here: **Unstable** (what
changes under normalisation and lower-casing) and **IgnorableBlocks**.

This is why the two ladders stand separately, on a common substructure
(`UnicodeSets`). A procedure with switches would be shorter and would raise the
question at every line while reading, "does that hold for labels or for local parts
now?".

**Punycode is computed ourselves** (RFC 3492), although .NET brings something
similar along with `IdnMapping`. The reason is not pride: `IdnMapping` brings its
own reading along (UTS 46 over ICU) and **maps where IDNA2008 refuses** — capital
letters for instance. Whoever wants to check whether a label is valid may not give
the check away to something that bends it into shape beforehand. Checked it is
against the eleven examples from section 7.1, in both directions.

**An A-label is not believed but recomputed.** Decode, apply the label rules to the
U-label, compute back — and if something else comes out than what stood there, it is
refused. Two cases make that vivid: `xn--TDA` means the same as `xn--tda` (Punycode
digits carry no case) and is nevertheless no valid spelling; `xn--abc-` packs pure
ASCII, and then the same label would stand there twice — once as itself, once in
wrapping. **Both are two addresses for the same thing, and exactly that IDNA is to
prevent.**

**Address literals go past that, and by prescription at that:** RFC 7622, section
3.2 allows an IPv4 address and a bracketed IPv6 literal beside the domain name.
`[::1]` is no domain name; colons are no label characters, and without this
exception the address would be invalid.

Nineteen mutations, all struck down — **two of them only after the tests became
sharper**, and both times for the same reason as in D5 and D36: the test case
already hit an earlier rule.

| Surviving mutation | Why it survived at first | The case that strikes it down |
|---|---|---|
| The ignorable characters do not count | U+3164 falls over **Unstable** already, U+00AD over the catching branch | U+FE00 and U+180B: variation selectors, category Mn — without this branch they would be **letters** |
| The IDNA check in the JID is no longer asked | All label tests ask `Idna` directly | A JID with `exa_mple.com`, `-example.com`, `a..example.com` |

The second is the more unpleasant: **the check was checked, its wiring not.** A
mutation that throws the result away and goes on got through the whole suite. The
same sort of gap as the guard from D19 — what puts the question has to be checked by
somebody itself.

**What stays open is the bidi rule** (RFC 5893): it demands `Bidi_Class` for every
code point of a label, and .NET does not deliver the property. Guessed from block
boundaries it would be the same approximation D42 abolished — here even more
consequential, for the rule decides about whole labels instead of about single
characters.

---

### D44. A table instead of a supposition ✅ — RFC 5893

The open point from D43. The reason there was right and the conclusion wrong:
`Bidi_Class` **cannot** be derived — but it can be **fetched**. Unicode publishes it
as `DerivedBidiClass.txt`, and for StringPrep the same way has existed in this
project for a long time: `tools/stringprep/generate.py` creates `StringPrepTables.cs`
out of the RFC text.

So `tools/unicode/generate-bidiclass.py`, after the same pattern. It loads the file,
reads the ranges and writes `Jabber/Common/BidiClasses.cs` — ten tables, 764 ranges.
**The eleventh class, L, is not written down:** it is the biggest and at the same
time the default of the Unicode file itself. What stands in no other table is L.

The difference to the approximation D42 and D43 were about is exactly this: **a
generated table can grow old, a guessed one can be wrong.** The Unicode version
stands in the head of the file, the generator beside it; whoever doubts lets it run
and compares.

**The rule is infectious, and that is its actual content.** As soon as a single
label carries right-to-left characters, the whole name is a "bidi domain name" — and
then *all* labels have to fulfil the six conditions, the ones out of pure ASCII as
well. `9abc.example` is a valid domain name, `9abc.אבג` is none. Whoever reads over
that builds one of two sorts of error: they never apply the rule, or they always
apply it and refuse names by the row that have existed for thirty years. Both sorts
have a test here.

**An A-label is unpacked for the rule.** `9abc.xn--4dbcagdahymbxekheh6e0a7fei0b`
looks in its ASCII wrapping like two left-to-right labels; in it sits Hebrew.
Whoever lets the bidi rule run over the wrapping never finds anything.

Ten mutations, all struck down — **one only after a sharpening, and for the fourth
time for the same reason** (D3, D5, D36, D43): the test case already hit an earlier
condition. `אבגa` does not check what it seems to check: it fails at condition 3 (a
right-to-left label ends in R, AL, EN or AN) and not at condition 2 (in a
right-to-left label L is inadmissible). Only `אaב` — the foreign character in the
**middle** — hits condition 2 alone. The same for condition 5 against 6.

And an error in the way of working that this time turned out lightly: I changed
**test files while the mutation run was going.** The later mutations thereby ran
against different tests than the earlier ones. Because the change only added cases,
the verdicts stayed valid - "struck down" stays struck down. Right it is
nevertheless not: the same rule holds as for the source, and for the same reason as
in D43.

---

### D45. The code point alone does not say it ✅ — RFC 5892, appendix A

The last open point from D42. Seven of the nine context-dependent rules were
missing, because they demand `Canonical_Combining_Class`, `Joining_Type` and
`Script` — and the answer is the same as in D44: **fetch instead of guess.**
`tools/unicode/generate-contexttables.py` writes `ContextTables.cs` out of three
Unicode files; the reading work both generators share now stands in
`tools/unicode/ucd.py`. Written down is only what the seven rules need: the virama
characters, four Joining_Type values, five scripts.

**"Context-dependent" means: the code point alone does not say it** — and this
sentence was not available at all in the old build. It was called
`ContextRuleSatisfied(CodePoint, Text)` and could therefore answer only rules that
look at the whole text (A.8/A.9). Three of the new rules ask after the character
**before**, two after the one **after**; at two identical characters in the same
string it would already no longer be clear which one is meant. The place therefore
belongs into the question: `ContextRuleSatisfied(CodePoints, Index)`. The caller
works on an array instead of on a sequence for that.

The difference becomes visible at a word that really exists: **`col·la` is Catalan
and a valid local part, `co·lla` is none.** The same characters, a different order,
a different answer — more than that is not to be said about "context-dependent".

A.7 falls out of the row: the Katakana middle dot does not ask after neighbours, but
after whether **anywhere** in the string Japanese script stands. It separates the
parts of a foreign word in Japanese text; without Japanese characters it separates
nothing.

Fourteen mutations, all struck down — **three only after a sharpening, and for the
fifth time for the same reason.** This time in its purest form: rule A.1 has two
sides (on the left a joining letter, on the right one), and my test case `a‌b`
violated **both**. It could therefore not show that each is checked for itself. Only
`a‌ي` (left wrong, right right) and `ب‌b` (the other way round) separate the two
halves — and a third pair with a transparent character in between shows that the
rule looks over it.

Incidentally a note that no longer held: the description of `Idna.IsValidDomain`
still said the bidi rule was missing — since D44 it does not do that any more. **A
comment that names a gap is useful as long as the gap exists, and after that a false
statement in a prominent place.**

With that RFC 7622 is completely implemented: code point level (D42), label level
and Punycode (D43), bidi rule (D44), context-dependent rules (D45).

---

### D46. A typing state promises nothing ✅ — XEP-0160, section 3

The last point under "Later → protocol", and the reason for the postponement was
the wrong one from the beginning. It read: "this client sends no such message, the
rule would be untested". That holds for the client — **only the rule belongs to the
server.** A test needs no client that sends a typing state to an absent person; it
needs a string on the wire, and that `SendRawAsync` has always written.

XEP-0160, section 3 names the exception at the `chat`: "with the exception of
messages that contain only Chat State Notifications (XEP-0085) content (such
messages SHOULD NOT be stored offline)". A typing state is a statement about *now*.
Handed in later at the logging in it says somebody is typing at this moment — and
that is then guaranteed no longer true. Ten of them moreover displace the messages
the store is there for.

**And the sender gets no error**, although D14 expressly ruled the silent discarding
out. That is no relapse but the limit of that rule: it protects an expectation.
Whoever sends a message wants to know whether it arrived; whoever sends a typing
state has lost nothing when it expires. A `<service-unavailable/>` for it would be
noise — and one that would come anew at every keystroke.

**Here the server reads a tree as the only place**, and the reason stands in the
rule itself: the question reads "are *all* children typing-state elements". A
`Contains` answers "occurs", not "occurs only" — and exactly this difference is the
prescription. The string glasses from D26 stay where they belong: at the switch that
decides *what* a stanza is.

Three decisions in doing so, each with a test:

- A `<thread/>` does not count as content — XEP-0085, section 5.3 demonstrates
  exactly this form.
- A message without text is not by a long way a typing state because of it: a
  receipt (XEP-0184) and a read marker (XEP-0333) have no text and are to arrive.
  The obvious shortcut "without a `<body/>` do not store" would be wrong.
- `normal` with the same content is stored. That is the letter of the section:
  there stands "SHOULD be stored offline" without a restriction. To draw the rule
  wider than written would mean inventing a prescription of one's own and calling
  it somebody else's.

Seven mutations, all struck down — one only after a sharpening, and the case is
pretty: the mutation checked the name instead of the namespace (`composing`). **All
my cases used `<composing/>` of all things** — the mutation was thereby invisible
although XEP-0085 knows five states. An `<active/>` suffices to strike it down.

For the second time in two points there moreover stood a statement in the README
that had outlived its truth: "A request from a far side to the server address stays
unanswered" — answered since D36. **A note about a gap needs the same drawing along
as the source**; otherwise the most honest line becomes the falsest.

---

### D47. Where to, actually? ✅ — the endpoint in the error text

Did the building of the connection fail, then the exception read "Unable to connect
to the remote server" — without the address. As long as the caller passed it along
themselves, that was bearable: they could look in their own source. **Since XEP-0156
(D41) it can come out of the `host-meta` of a foreign domain**, and then it stands
nowhere they could look.

So exactly this one call is wrapped: what `ClientWebSocket.ConnectAsync` throws
comes out as an `XMPPProtocolException` that names the endpoint and carries the
original error along as the `InnerException`.

**That is no climb-down against D31.** There it was about the *stack* of the
original error — "for the caller the place is interesting at which it went wrong".
Exactly that does not hold here: the stack ends in `ClientWebSocket.ConnectAsync`
and says nothing one does not know already. What is missing is the address.
Everything after it — negotiation, SASL, binding — stays unchanged and still throws
its own exceptions; an `AuthenticationException` is one as before, and the way of
reconnecting still decides on it.

Two limits to that, both with a test:

- **An abort stays an abort.** Whoever pulls their token gets their
  `OperationCanceledException` and not the message about the endpoint - otherwise
  their own abort could no longer be told apart from a failure.
- **Named is the endpoint used, not the default.** The test lets the discovery find
  `wss://127.0.0.1:1/ws`; exactly this address has to stand in the message. Without
  it "name the built-in default" would be a passing solution — and that would keep
  quiet about precisely the case the whole change is there for.

Four mutations, all struck down, without sharpening.

---

### D48. The transport nobody misses 🕓 — TCP becomes optional

The TCP transport for the client wanders from "Later" to "optional". The extent
has been measured since D34 and has not changed; **what has changed is the insight
that nobody is waiting for it.** This client speaks XMPP over WebSocket, and all
three servers it runs against — Prosody, ejabberd, our own test server — offer
that.

With that what gave the list its reason in D38 holds for it: not wrong, not
urgent, and without a use case not checkable either. A transport no caller uses
could only be measured against an invented course of events — and that is exactly
the sort of test that checks its own invention.

**The way back stands with it, as at every point of this list:** a server this
client is to reach that offers no WebSocket endpoint. Then the use case exists and
with it the counter-check — Prosody listens on 127.0.0.1:5222 in this environment.

With that "Later → transport" is empty. What stays there are two points of the
test suite, three at the server and the structure.

---

### D49. The number nobody measured ✅ — the `h` in the `<failed/>`

The point was called "answer the XEP-0198 `<resume/>`" and had stood under
"Later → server" since 26 July. **R1 settled it on 28 July**, R2 and R3 checked the
resumption afterwards against our own server and against Prosody — the list only
never learned it. A settled point that stays standing is not merely paper: it
covers up what of it really was still open.

Open was the **refusal**. The server answered every failed `<resume/>` with

```xml
<failed xmlns='urn:xmpp:sm:3' h='0'><item-not-found .../></failed>
```

and the `h` in it was no information but a claim: *"Of everything you have sent,
nothing has arrived."* Under XEP-0198, section 5, the attribute is voluntary ("MAY
also include") and means a measurement — how far the server had got on the old
stream. Measured nothing had here.

**Without consequence it was only because nobody was listening either.**
`ProcessFailed()` did not take the frame in at all and declared every unacknowledged
stanza lost. Both errors together yielded a coherent picture — the wrong number was
read by nobody, and the client got by without it because it held everything to be
lost anyway. Exactly that way errors survive in pairs.

What holds now are three cases instead of one:

- **Unknown identifier** — no `h`. The normal case after a restart or after the
  clearer has been there: the server knows nothing and says nothing.
- **Foreign account** — no `h`. The number would betray that this stream exists and
  how much has run over it; out of a guessed attempt would become a probe.
  Information gets only whoever would have access anyway — the same limit as at the
  taking over itself (R2).
- **Expired but still there** — the real `h`. The case the section names expressly
  ("an earlier session that has timed out").

On the client side `ProcessFailed(xml)` now reads the state over `ProcessAck` — the
same modulo arithmetic as at every `<a h='…'/>`, for two understandings of the same
computation are one too many. Lost afterwards is only what was open **beyond** it.
That is no blemish: section 4 recommends sending the lost again — on the old basis
that delivered everything a second time.

**A test switch, and this time one that is needed.** `SweepResumableStreams` stops
the clearer. Without it the third case can only be hit in a race: the pass goes at
the beat of a second, and what it has cleared away the server no longer knows — the
window is at most a second wide in operation.

**The mutation that survived at first was exactly this switch.** With the usual
200 ms of waiting time the returner simply got ahead of the clearer, and both new
tests passed even when the switch was without effect — they won a race they should
not have run at all. Three seconds of waiting time later the case is brought about
instead of hoped for, and the mutation falls.

Seven mutations, all struck down: `h='0'` instead of leaving out, `h` never named,
`h` to a foreign account as well, deadline not checked, client does not read the
state, frame does not reach the client manager, clearer not stoppable. The first
six have run once more after the change to the tests — a verdict about a version
that no longer exists is none (see D44).

At the server two points thereby remain: offer SCRAM, and create stanza errors
where there is no switch for it as well.

---

### D50. An account that does not exist ✅ — and a source that says nothing

Again a point that was older than its settling: "offer SCRAM so that the SCRAM path
of the client is checked integratively". **S2 did that** — the server offers
SCRAM-SHA-256, SCRAM-SHA-1 and PLAIN, the client takes the strongest by itself, and
with that the whole suite runs over SCRAM-SHA-256. It even stands word for word in
S2 ("checked integratively for the first time"). The list again did not learn it.

Open was something S2 had noted itself:

> An unknown account is refused before the exchange begins. With that the server
> betrays whether an account exists; **RFC 5802 §7** recommends carrying on with a
> made-up salt.

**The source given is not right.** RFC 5802 §7 is the formal syntax, and the RFC
recommends a made-up salt in no place — in this very syntax it even carries an
`unknown-user` as an error value and leaves it to the server whether it replaces
the real reason by `other-error`. The recommendation that was meant stands elsewhere
and is clearer: **RFC 6120 §13.11, "Directory Harvesting"** — "not reveal whether or
not an account exists at a server when an entity attempts to authenticate". A
sentence that stood there wrongly cited twice (in the work plan and in
`UnknownUser_DoesNotStart`) shows nothing; it only looks like it.

**The error value was never the problem.** Both cases got `<not-authorized/>`
before already, and §6.5.10 covers both expressly: "this might include, but is not
limited to, the case in which the user does not exist". Betrayed the **course of
events** did:

| | first message | second message |
|---|---|---|
| Account present, password wrong | `<challenge/>` | `<failure/>` |
| Account not present | `<failure/>` | — |

One round of difference, and a list of names is sorted in one pass.

Now the exchange runs to the end for an unknown name as well, with **made-up
credentials out of the user name and a server key**. Three properties, and each of
them has a test of its own, because each on its own defeats the measure:

- **constant** — a salt that turns out differently at every attempt is itself the
  information; the one of a real account stands fast. Asking twice would suffice.
- **different per name** — a fixed, built-in salt would be the worst solution of
  all: two names with the same salt do not exist among real accounts.
- **not to be predicted** — the server key is random, otherwise the one asking
  recomputes the made-up salts themselves and sorts as before.

To that iteration count and length of salt as at a real account; both stand openly
in the server-first-message.

**What that does not achieve stands with it:** across a restart the made-up salts
change, the real ones do not — the server key lives in the process. A lasting one
would belong in the account store. And **PLAIN** stays untouched: there the course
of events is the same in both cases anyway, only the running time differs (a real
account computes PBKDF2, an unknown one does not). To close that would be easy, but
a test for it would measure the machine and not the code — this is why it is named
here and not silently gone along with.

Seven mutations, six struck down: fail at once, salt random, salt the same for all,
iteration count deviating, salt shorter, safeguard against a login without an
account removed. **The seventh survives and is meant to:** the made-up *keys* hang
on the name as well, and no test can notice that — they never reach the wire. Over
the StoredKey only the comparison runs, and the server-final-message, in which the
ServerKey sits, exists only at a successful login, which here never exists. The
derivation stays all the same: it costs nothing and is the construction one can
defend.

The one test that does exist for it had to borrow the case:
`AValidProof_IsNotEnoughWithoutAnAccount` slips the **real** credentials to the
exchange as made-up ones. The proof is then right — and is refused all the same,
because no account stands behind it.

At the server one point thereby remains: create stanza errors where there is no
switch for it as well.

---

### D51. An address that is none ✅ — `<jid-malformed/>`

The last point of the server list, and again it was long since settled by half:
the server has created a whole row of stanza errors of its own accord since D26 to
D50 — `<bad-request/>` for an unknown IQ type, `<service-unavailable/>` for an
undeliverable recipient and for a `groupchat` to an account,
`<remote-server-not-found/>` for an unreachable domain, `<item-not-found/>` for an
unknown disco node. The switches have long since not been the only source.

**One condition was missing completely, and it was the one everything lay ready
for.** `<jid-malformed/>` (RFC 6120, section 8.3.3.8) did not appear in the whole
server — the word stood at exactly one place in the source, in the comment of
`JidFormatException`. And the check behind it has existed **completely since D42 to
D45**: RFC 7622 with PRECIS, IDNA2008, the bidi rule and the context-dependent rules
from appendix A, computed against the tables of the UCD.

The server never asked it. `JidUtilities` appeared in `XMPPServer.cs` exactly once,
in `AreEqual` at the comparison of two full JIDs. What came in went into the
delivery, and an impossible recipient looked there like an absent one: the sender
got silence or a store nobody ever fetches them out of.

**That is the same pattern for the third time.** In D43 the IDNA check was finished
and not wired in the JID, in D45 the context-dependent rules. A checked rule without
a caller is no half rule, but none — and nobody notices it, because its own tests
are green.

The check sits **before the switch**, at one place for all three types: every branch
behind it puts its own questions, and this one belongs to none of them. Three limits
to that, each with a test:

- **No `to` is no wrong `to`.** A stanza without an address is directed at the
  server (§8.1.1.1), and undirected presence never carries one. The mutation that
  treats both alike lames half the suite — without presence no session counts as
  available.
- **On an error no error follows** (§8.3.1). Discarded the stanza is all the same:
  deliverable it is not after all.
- **The sender of the refusal is the server**, not the intended recipient.
  `<service-unavailable/>` answers in the name of a recipient, because the server
  has answered for them there; here there is none — the address is none, so nobody
  has looked in.

Five impossible addresses in the test, and each for a different reason: `alice@`
comes out at a comparison against two empty strings already, `alice@-localhost` only
at the label rule from RFC 5891, `al ice@localhost` only at the PRECIS
IdentifierClass. A single one would leave open how far the check reaches.

**The gap that came out to me myself:** no test held fast that the refused stanza
really ends as well. A check that answers and afterwards delivers all the same would
not have been distinguishable from the right one —
`ARefusedStanza_IsNotDeliveredAnyway` therefore sends to `bob@…/`: no JID, but the
part before it belongs to a logged-in account, and over the way for bare JIDs it
would arrive at Bob.

Seven mutations, none survives the run:

| | Mutation | struck down by |
|---|---|---|
| X1 | the check falls away | 8 tests |
| X2 | a missing address counts as a wrong one | see below |
| X3 | error type `cancel` instead of `modify` | the five impossible addresses |
| X4 | the sender is the intended recipient | the same five |
| X5 | an error stanza is answered as well | `AnErrorStanza_IsNotAnsweredWithAnError` |
| X6 | refused, but handed on all the same | `ARefusedStanza_IsNotDeliveredAnyway` |
| X7 | the `id` of the request gets lost | `AnIqToANonJid_KeepsItsId` |

**X2 is struck down not by an assurance but by the protection against hangers** —
and that is itself the finding. Does a missing address count as a wrong one, then
every undirected presence is refused; no session ever becomes available, and the
building of the connection of the client waits for it **without a deadline of its
own**. The first run therefore stood for 74 minutes until I broke it off; with
`--blame-hang-timeout 3m` the test run breaks off after three minutes with a hang
dump. Get through the mutation never could — passed is something other than crashed
—, but measured it no test did.

**Two lessons out of the breaking off, both dearly paid:**

1. *The protection against hangers belongs on every mutation, not only on the one
   one expects it from.* The script has had the switch since M2 and I had not set
   it.
2. *A broken-off mutation run leaves the source mutated behind.* `mutate.ps1` only
   resets when `dotnet test` comes back — is it shot down, then the mutation still
   stands there. The backup from the moment of the mutation caught it; without the
   check "is my line there again" it would have wandered into the commit. Exactly
   that was already once the cause in D39, only the other way round.

Incidentally: the hang dump lays 219 MB down under `Jabber.Tests/TestResults/`, and
the directory stood in no `.gitignore`. A `git add -A` would have taken it along.
Stands in it now.

---

### D52. Silence is an answer too ✅ — the silently discarded case

The first of the two finds from D51. In `StoreOfflineOrRefuseAsync` there stood:

```csharp
if (GetAccount(BareOf(to)) is not { } account)
    return;
```

A message to an account that does not exist disappeared. RFC 6121, section 8.5.1
allows that expressly — for an unknown recipient `<service-unavailable/>` **or**
silence stand to the choice.

**Free the choice is nevertheless not.** It has to be the same as for an existing
account that is just not watching, otherwise it answers a quite different question:
*does this account exist?* And on the most convenient way there is — send a message
and look whether something comes back. That is the same question as in D50, only
without a login.

Apart it fell as soon as the store did not accept:

| | store on | store off or full |
|---|---|---|
| Account present, absent | silence (stored) | `<service-unavailable/>` |
| Account not present | silence (discarded) | **silence** |

In the right-hand column stands the information. On a server without an offline
store every list of names is sorted in one pass.

**Asked is therefore no longer "is there an account", but "would the store accept
it".** For an unknown one the store is empty, and an empty one accepts as long as
anything fits in it at all:

```csharp
account?.StoreOfflineMessage(…) ?? MaxStoredOfflineMessages > 0
```

**The second summand is the point.** A plain `?? true` would be right in 99 out of
100 cases and wrong in the hundredth: at `MaxStoredOfflineMessages = 0` an empty
store accepts nothing either, the existing account gets an error — and the unknown
one would have kept silent again. `AFullStore_RefusesForBothAlike` holds exactly
that fast, and the mutation `?? true` dies at it.

The more important counter-check however is `WithTheStore_NeitherRecipientIsTold`:
"just always answer for unknown ones" would be the obvious solution and would hit
**exactly beside it** — at a switched-on store, that is, at the default, the
existing account would then get silence and the unknown one an error. The question
would be answered again, only the other way round. The test was the only one of the
three that was green from the start; without it the improvement that made it worse
would not have come out.

Four mutations, all struck down: discard silently again, `?? true`, `?? false`, and
no longer ask the switched-off store.

Created for the unknown recipient is nothing — the test looks. Handed in later
nothing ever is to them either; that is the difference between "acts as though
something had been stored" and "stores", and nobody notices it, because the account
does not exist.

---

### D53. The same check, a different door ✅ — `<jid-malformed/>` over the border

The second find from D51. The check of the `to` held only for stanzas from clients;
what came over `AcceptFromRemoteAsync` from a far side was checked on origin and
responsibility and then delivered. **There it hits the more probable case:** our own
client is written by the same library, the foreign implementation is not.

**On looking, the `from` had the same gap, and that is the more serious one.**
`DomainOf("al ice@left.example")` obediently delivers `left.example`, the check of
responsibility is satisfied, and a stanza with a sender address that is none runs
through. To compare fragments and to call the result "foreign domain" is no check.

The two cases weigh differently, and in that lies the actual decision:

- **`MalformedSender`** goes the same way as `ForeignSender`: RFC 6120, section
  8.1.1.1 calls both an invalid `from`, the stream ends with `<invalid-from/>`. The
  reason carries just the same — whoever once sends something without an address
  does it again at the next attempt.
- **`MalformedRecipient`** costs only the one stanza, to that a `<jid-malformed/>`
  back to the sender. That is a typing error in an address and no statement about
  who is speaking there. Did it break the federation off, the check would be worse
  than its use — `AMalformedRecipient_DropsOnlyThatStanza` holds the limit fast.

**The order is itself a statement** and therefore has a test case of its own. At
`bob@-right.example` the domain is already none; `IsLocal` would hold it to be that
of a third party. Stood the check behind it, the stanza would be refused rightly and
**given the wrong reason** — the sender would look for the error in the wrong place.
The mutation that does exactly that dies at this case and at no other.

The frame of the error from D51 is drawn together into **one** version
(`JidMalformedError`) in doing so. Two spellings would have differed only in small
things, and exactly those would have been the difference nobody notices: a client
that gets a different type of error over the border than in its own house has two
cases to handle where there is one.

Seven mutations, all struck down: sender not checked, recipient not checked,
recipient only after the question of responsibility, error stanza is answered,
refusal names the recipient as the sender, an impossible sender no longer ends the
stream, and — the counter-direction — every refusal ends the stream.

An observation on the side that saves time next time: in the mutation runs there
stood **11 skipped** tests instead of the usual 7. No riddle, but the missing
environment variables `JABBER_*_CERTS` — `mutate.ps1` does not pass them on. For
these mutations it was without consequence (none of them concerns the foreign far
sides), but a mutation in the S2S transport would have been measured there against
fewer tests than the name of the suite promises.

---

### D54. A guard nobody has to think of ✅

The point read: *the wiring of the guard is a mechanical property and held by no
test. Would somebody take the `AssertClean()` out in a single fixture, it would not
come out.* Secured it was by a check of the source by hand — "no `new XMPPServer(`
without `Watched(…)`" (D19), 39 places of creation in 17 files.

**Not secured, but abolished.** A test that checks that every fixture writes the two
lines would have been only a second place at which the same forgetting is possible:
it would have read the source and measured nothing, and for the fixture of tomorrow
it would have done nothing.

Instead every `XMPPServer` reports its arising — an `internal static event
OnInstanceCreated`, set off at the end of the constructor —, and an `ITestAction` at
the assembly level hangs itself on every one of them. With that the guard is no
longer a property somebody has to produce, but one that holds of itself.

Three lines of production code solely for the test suite are a decision and no
matter of course. They are defensible because they are `internal` — outwards the
server says nothing about it —, and because the alternative was to go on relying on
the attention of humans. The server carries a dozen test switches anyway; this is
the first that does not change its behaviour but only watches.

**The guard per fixture stays.** `InternalErrorGuard` delivers `InternalErrors` for
the tests that want to *look at* the reports. What falls away is its
indispensability: whoever forgets `Watched(…)` or `AssertClean()` in future loses
nothing any more. `Expect()` passes the intention on to the global guard —
otherwise a fixture would have to say twice that its error is wanted, and the second
place would again be one to forget.

**The test without which the whole thing would be worthless:** that the new guard
also *lets things fail*. The worst version is the one that takes everything in and
never makes anything of it — it looks like a safeguard, is none, and the suite stays
green. Exactly the same trap `InternalErrorGuard.Record` already defused, and for
the same reason the taking in now exists separately from the hanging on here as
well.

To that the separation between two tests: would a report stay standing, it would
come out only to the *following* test — and which one that is the test runner
decides. The test therefore reproduces the transition itself: report, let it fail,
begin the next test, look.

**The first full run with a sharp guard was clean.** The rule about the source from
D19 had therefore been kept without a gap — only by hand. Six mutations, all struck
down: arising not reported, guard makes nothing of the reported, does not clear up
between two tests (24 tests fall with it), hangs itself on no server, does not pass
the intention on, and runs once per suite instead of per test.

The most revealing is the third: **a missing line drags every report into all
following tests.** Exactly for that the transition between two tests stands there as
an assurance of its own and not as a hope about the order of the test runner. And
the fifth shows the reverse side of the new reach: without the passing on of
`Expect()` the five tests fall that set off an internal error on purpose — the guard
over all servers sees what is wanted as well.

**A run that measured nothing looked like a passed one in doing so.** The first
attempt at the full pass reported `782 succeeded, 25 skipped` — green. The far sides
were running, the certificate paths were readable; the environment variables had
only not reached the test process, because the run had been started over the Bash
shell instead of over PowerShell. **The number of skipped tests is the only thing
that distinguishes the two** — 7 means "both foreign servers stood", everything
above it means "the federation was not touched". Repeated, this time rightly: 800
green, 7 skipped.

---

### D55. A number where a relation was meant ✅ — the flaky test is explained

`NonzasDoNotAdvanceTheCount` against Prosody, come out in D34 as **one** failure in
one full run and afterwards not to be repeated in twenty targeted executions. The
recording from D35 never fell due — cleared up the case is all the same, and out of
the two numbers that already stood in the log at that:

```
Wir haben Nonzas mitgezählt.               Expected: 6  But was: 8
Prosody hat andere Nonzas mitgezählt.      Expected: 8  But was: 6
```

The starting state was 3, Prosody acknowledged **6** — that is, exactly the three
messages of the test, and not a single one of the six nonzas. **Prosody counted
rightly, and we did too.** At our end there stood only two stanzas more in the
counter that this test did not send and that went out after Prosody's `<a/>`.

With that the obvious explanation — "one side counts nonzas along" — is exactly the
one that does not hold. A client sends of its own accord: it answers what comes in,
and **when** that happens the test does not determine. The three messages go to our
own account and come back; what the client does thereupon falls into the window
between the acknowledgement and the reading of the counter.

**The error lay in the test, not in the counter.** It checked "the state has risen
by exactly three" — a number. Section 2 however says no number, but a relation: *the
counter rises by the stanzas and by nothing else.* Exactly that now stands there,
measured against the recording instead of against the intention:

```csharp
Assert.That(sm.OutboundCount - before, Is.EqualTo(Counted(outgoing)));
```

Three is only the lower bound any more, so that anything is measured at all, and a
fourth assurance demands at least three **nonzas** in the outgoing — otherwise the
test would not check its own heading.

**Counted is with a version of the rule of its own**, not with
`StreamManagementManager.IsCountableStanza`. That is the function whose result is
checked here; took the test it, then it would compare a number with itself and would
pass even when it answers wrongly — the same separation out of which the test server
counts independently as well.

To that a round of asking instead of a single `<r/>`: what goes out after the last
`<r/>` would otherwise stay unacknowledged for ever, and the equality of the two
states would never come about. Three rounds, each with an asking of its own.

Four mutations, all struck down: count everything outgoing, count nothing outgoing,
the counter jumps by two, and only `<message>` counts. The first is the actual
probe — it falls in both derivations, against Prosody as against ejabberd.

**And the tool is repaired along:** `mutate.ps1` now passes the `JABBER_*_CERTS` on
(see the observation in D53). In all runs of this entry there stood `skipped: 0` —
before it would have been half the tests, and the mutation would have measured
nothing at all against the foreign servers.

---

### D56. Forty runs that could refute nothing ✅

The second flaky test, and it is the counterpart to D55: there the explanation was
wrong, here it was the **refutation**.

`TheStreamSurvivesABrokenConnection` fell once in D16 with "the stream was not
resumed within 15 seconds". D33 thereupon measured — forty executions, all between
519 and 669 milliseconds — and concluded from that that the explanation "tight
under load" does not hold. The deadline stayed.

**The conclusion was wrong, and out of arithmetic at that.** The client may come
back five times in this test and waits in between with doubling, beginning at 300
milliseconds:

| Attempt | 1 | 2 | 3 | 4 | 5 | Sum |
|---|---|---|---|---|---|---|
| Waiting time before | 300 ms | 600 ms | 1.2 s | 2.4 s | 4.8 s | **9.3 s** |

Of the 15 seconds there therefore remained **5.7 for five complete buildings of a
connection** — negotiation, TLS, SASL, bind, resumption. Two failed attempts
suffice, and the deadline is exceeded while the client behaves exactly as it is
set.

**The forty fast passes do not refute that — they all got through at the first
attempt.** About the case with repetitions they say nothing. A mean out of nothing
but successful runs does not bound the outlier; it describes only what it looks
like when nothing goes wrong. The distribution is two-peaked, and measured was
exclusively the front peak.

The patience is therefore no longer a guessed number, but the sum of what the
client may do: the waiting times of its own policy plus three seconds each for the
attempt itself. For this setting that is a good 24 instead of 15 seconds. The
message now also names at the failing what the deadline consists of — otherwise
the next reader computes the same thing over again.

**What cannot be brought about cannot be held by a test that waits for its
occurring** — the failure occurred once and was afterwards not to be repeated in
forty executions. Recomputed it can be however:
`ThePatienceCoversWhatTheClientMayTake` checks the deadline against the 9.3 seconds
computed by hand plus five attempts. The numbers stand there written out and not as
a call of the same formula — otherwise the test would check them against
themselves, the same separation as at the counting in D55.

It is at the same time the only check of this suite that gets by without a far
side: it computes instead of waiting. Three mutations, all struck down: back to the
fixed deadline, the setting up costs nothing, only the first attempt counts.

**With that the cause is named but not proved.** Proved is that the old deadline did
not cover the set course of events; whether exactly that struck in D16 stays the
most probable explanation. The difference to before: it fits the data instead of
contradicting them.

---

### D57. Eleven members, three decisions ✅

"Decide about unused public members: use or strike." The list had stood in the
README since it existed. **The first step was not to believe it** — it warns itself
that it "grows old in the wrong direction", and exactly that had occurred:
`ResumeAsync`, `GetUnackedStanzas` and `OnStanzasLost` are long since used, the
last of them since D49. Three of eleven entries were plainly wrong.

**Used (3):**

- **`RosterStanzaBuilder.GetRoster`.** `XMPPConnection` put the same request
  together by hand beside it — two spellings of one stanza. The subtlety stood in
  only one of them: an *empty* `ver=''` is no placeholder but the announcement "I
  can do versioning but have nothing yet" (RFC 6121 §2.6.1). It now stands in the
  building block, where it belongs.
- **`RosterStanzaBuilder.Unsubscribe`** over a new `CancelSubscriptionAsync`. Of the
  four transitions from RFC 6121 §3 the client offered three; the fourth was
  missing although the building block stood there and the server has mastered it
  since S3b. It did not come out **because the test bridged the gap**:
  `Unsubscribe_EndsTheOwnSubscription` wrote the presence itself. A test that
  checks past the client holds the behaviour and hides that there is no way there.
- **`DiscoInfo.HasFeature`** — by a test that put the question past the list of
  features before.

**Struck (8):** `MessageReceipt` (the type documented itself that nobody creates
it), `ReceiptTracker.GetTimedOutMessages` (there is no deadline that could run out),
`PubSubManager.OnSubscriptionResult`, `PubSubBuilder.Retract` and `DiscoverNodes`,
`CarbonManager.DisableIq` and the five `DiscoInfo.Supports*`.

The five shortcuts are the most instructive case: each was one line over
`HasFeature` and carried its namespace built in with it. They could do nothing
`HasFeature` cannot — but they kept a second copy of every namespace, and that
grows old on its own.

**The build is now free of warnings.** `OnSubscriptionResult` was the only warning
(CS0067, "is never used") and stood in every output over dozens of runs. A warning
that is always there becomes wallpaper — and the next one that comes along then does
not come out any more.

Three mutations on the newly used, all struck down: the cancellation sends
`unsubscribed` instead of `unsubscribe`, the roster request always leaves the
version out, `HasFeature` says yes to everything.

**What the striking is not: a statement about XEP-0060.** The point under "optional"
stays as it was — what was missing there was never the report, but the correlation
of IQ result and request. Whoever builds it declares the event again in the same
hour. An event never set off is no half implementation, but a promise without
backing.

**And the list does not come back.** A standing enumeration of unused members is a
bookkeeping nobody keeps: it is right on the day of its arising and never again
afterwards. What is unused the compiler decides (at events) or a search (at
everything else) — both in seconds and always current.

---

### D58. One door for everything that goes to the console ✅

The point read: "the standard console logger writes into the same console as the
input line and takes the prompt apart. An `ILoggerProvider` of its own over the
**synchronised output** would be the clean solution."

**The synchronised output did not exist.** What existed was an agreement: every
handling of an event bracketed its output by hand in `ClearCurrentLine()` …
`WritePrompt()` — eleven times the same two lines. Whoever forgets one of them
notices it only in operation, and **a lock lay over none of them**. The events come
out of the receiving thread, the log out of any one at all; two simultaneous outputs
interleave in the middle of a word, together with the colour the one has set and the
other has put back.

The logger was therefore only the most conspicuous of three cases of the same
problem.

`ConsoleOutput` is now the one door. It can do two things:

- `Write(w => …)` for an output in one go,
- `Begin()` for those that cannot be put into a callback without becoming
  unreadable — the PubSub output changes the colour in a `switch`. The scope holds
  the lock until leaving and then draws the prompt along.

With that the eleven brackets shrink to one line each (`using var scope =
Output();`), and the logger goes through the same door — that is the whole
difference between `AddSimpleConsole` and `ConsoleOutputLoggerProvider`.

**Two small things that fell out along the way:**

- The full category name is the type name together with the namespace, here about
  fifty characters — on a console with an input line half the width for a piece of
  information that is the same in every line. Only the last part stands there now.
- `ILogger` passes the exception through **separately** from the text, and the
  formatter leaves it out. Whoever does not append it themselves logs "connection
  lost" and keeps quiet about what at.

**The part of the project that had no tests at all up to here** now has eight.
Checked it is against a `StringWriter` with a given width: on a test runner there is
no window, and the test is to delete the line and not to measure the environment.

Five mutations, all struck down: do not clear the line, do not draw the prompt
along, lock only half removed (that throws at the leaving and takes all eight with
it), logger writes past the output — and **the lock removed completely**. The last
is the interesting one: it kills **exactly one** test,
`ParallelWriters_DoNotInterleave`. With that it is shown that it really measures the
mutual exclusion and does not only run along.

A test that was red at the first run was wrong by the way and not the code:
`WriteLine` ends under Windows in `\r\n`, and "the output contains no carriage
return" is therefore never true. Meant was the sequence of deletion at the beginning
— checked is now the beginning.

---

### D59. A time that stands there and is not right ✅ — XEP-0203 read

The server has always written the delay stamp —
`AStoredMessage_CarriesADelayStamp` has held fast since D14 that every message
handed in later carries a `<delay/>`, with UTC time and the server as the originator.
**The client has never read it.** `urn:xmpp:delay` did not appear in its whole
source, and `XMPPMessage.Timestamp` was according to its own documentation "moment of
the receiving (local clock)".

The consequence was a lie with a time on it: a message from yesterday evening
appeared after the logging in with the time of now. **That is worse than a missing
piece of information** — it invites answering a question that has long since settled
itself.

Of all seven points of the list of extent that was the only one at which something
wrong was shown instead of something missing.

`Timestamp` is now the time at which the message was **written**, `ReceivedAt` the
one of the receiving, `IsDelayed` the difference between the two. Read the stanza is
where it is still there — in the connection; the `DateTime.Now` in the client that
overwrote the information is gone.

**Two subtleties, both with a test of their own:**

- **Only direct children.** A carbon (XEP-0280) and a forwarding (XEP-0297) bring
  the stamp of the *inner* message along in their `<forwarded/>`. Whoever searches
  the whole stanza dates the outer one to the time of the inner one — and is wrong
  exactly when it matters.
- **Only with a zone.** That came along through a surviving mutation, and it was the
  most instructive of the day: `RoundtripKind` against `AssumeUniversal` could not
  be struck down. The reason was no weak check, but a gap behind it — a stamp
  **without** a zone offends against section 3, could however be read and was
  interpreted as local time. **The worst of all readings:** the message shifts by
  exactly the difference of the zones and looks completely plausible in doing so.
  Now it counts like no stamp.

After this sharpening the same mutation is **equivalent instead of surviving**: with
a forced zone the two readings can no longer differ, for `AssumeUniversal` takes
hold only where no zone stands. A survivor whose equivalence can be proved is
something other than one that stands there unchecked.

Five mutations: four struck down (stamp not read at all, whole stanza searched,
unreadable stamp throws instead of saying no, zone no longer demanded), one
equivalent.

The console now shows a message handed in later with a date and the note "(handed in
later)" — without the date a time from yesterday would look like today.

---

### D60. "I meant: tomorrow." ✅ — XEP-0308

The correction is an ordinary message with an `id` of its own and the **complete**
text; the `<replace/>` names only which one it replaces. That is intentional: a
recipient that does not know the extension shows it as a second message — ugly, but
complete. Whoever sent only the changed part instead would leave an empty line
behind at their end.

**The limit from section 5 is the actual decision.** Corrected can be only the
message sent last to **the same recipient**. This is why the client remembers the
last id *per recipient* and not in total: a single note would be wrong after every
change of subject — and wrong in such a way that the correction lands at the
previous partner in conversation. The mutation that separates the remembering from
the recipient falls at exactly this case.

And the correction itself becomes the last message, so that a correction can in turn
be corrected. No special case, but the usual one: whoever mistypes mistypes in the
correction as well. Did the second correction still point at the original, the first
would hang in the air at the recipient's end.

**At the receiving it is reported, not decided.** `ReplacesId` and `IsCorrection`
stand at the message; what becomes of it is the business of the surface. A console
cannot take back what is written — it puts a `✎` at the sender and shows both
versions. That is more honest than keeping quiet about the correction: the reader
sees that there was one, and which one holds.

Incidentally the parameter list of the message event has disappeared. It had become
longer with every extension — five values, with the delay stamp eight, with the
correction nine —, and **a row of similar strings whose meaning hangs only on their
position is a confusion waiting for its opportunity.** The connection now puts the
`XMPPMessage` together itself; it is the only place anyway at which the stanza is
still there. On exactly that the delay stamp in D59 had gone past.

Six mutations, all struck down: note not read, whole stanza searched, empty `id` as
the target, `<replace/>` does not go out along, correction does not become the new
last one, the remembering does not hang on the recipient.

Announced the extension is in disco#info (section 4) — without the announcement the
other side has to assume that its correction appears as a second message, and then
prefers to send none.

---

### D61. When nobody is looking ✅ — XEP-0352

The protocol is read in one afternoon: two nonzas, `<active/>` and `<inactive/>`,
announced in the features after the login (section 4.1), and **no answer to them**
(section 4.2) — a confirmation would wake the device at exactly the moment at which
it lies down to sleep.

The work sits elsewhere. **What may be held back the server decides**; the XEP names
only examples in section 3. My guideline: *held back is only what will still be true
later.*

- **Presence waits**, and the last one per full JID replaces the earlier ones ("push
  the latest presence from each contact"). Per full JID and not per human: two
  devices are two presences, and the one may not displace the other — otherwise
  Bob's telephone would disappear from the list because his computer has signed off.
- **A chat state is dropped**, not kept. That is the only point at which anything is
  lost, and it is the most important one: a "is typing" from earlier is at the
  handing in later no longer a late piece of information, but a wrong one.
- **Text, `iq`, errors and every nonza go out at once.** XEP-0352 is a saving
  measure for the battery and no do-not-disturb function for the human in front of
  it. An `iq` is moreover a question with a deadline — whoever holds it back answers
  it after it has run out, and the answer would come to a question nobody is putting
  any more.
- A subscription request is a presence and nevertheless no report of presence: it
  waits for the decision of a human (RFC 6121, section 3.1.3) and goes out at once.

**Two subtleties that show themselves only at the building:**

- **What is held back goes out before the stanza that empties the buffer.** Without
  this rule Bob's message would overtake his own presence, and RFC 6120, section
  10.1 expressly demands the order between two entities. Alice would otherwise see
  first "Bob writes: on my way" and after that that Bob has gone online.
- **A nonza does not empty the buffer.** An `<r/>` of the server (XEP-0198) asks
  after the counter of what has come in and carries no order; did it empty the
  buffer, then every count query would be a wake-up call through the back door. The
  counting stays coherent in doing so, because what is held back is not sent and
  thereby not counted either.

**The buffer has an upper bound** (`MaxHeldWhileInactive`, default 100). A client
that declares itself inactive and then does not come back again would otherwise
force unbounded memory on the server with a single `<inactive/>`. At an overflow the
whole buffer goes out instead of anything being thrown away: the client then gets
traffic it did not want at that moment — the friendlier of the two possibilities.

**And at the end of the connection nothing stays lying.** What was held back has
never reached the client and would not have landed in the buffer of unacknowledged
stanzas either — a resumption would not find it, and nobody would learn of it, for a
stanza never sent is missing from no counting either. The farewell therefore empties
the buffer first; at a kept stream it thereby goes its accustomed way.

**Section 5.2 takes the question about the resumption off one's hands:** "stream
resumption does not affect the current CSI state, which always defaults to 'active'
for new and resumed streams." The server therefore deliberately does *not* take the
state over — and the client declares itself inactive anew after every setting up,
for the device lies in the same pocket as before. Without this repetition every
disturbance would be a silent end of the saving measure, and nobody would notice it:
everything goes on working after all.

Without an announcement the client sends nothing, and without an announcement of its
own the server does not obey. The second case is the more dangerous one: a server
that keeps silent and holds back all the same would let the client hold its contacts
to be quiet. Before the login it does not hold either — otherwise somebody not
logged in would have a state at a session that belongs to nobody yet.

To section 6 (Security Considerations, "servers MUST NOT reveal the clients
active/inactive state to other entities on the network") there was nothing to do and
that is the point: the state changes nothing about the presence and leaves the
session nowhere — there is no automatic "away" that would show it to the contacts.

**21 mutations, all struck down** — subscription request waits, text does not count,
an empty `<body/>` counts as text, all children instead of only the extensions, a
message without an extension expires, replacement per human instead of per device,
no replacement, `iq` held back, nothing held back at all, buffer not taken along,
buffer emptied by nonzas as well, `<active/>` hands in nothing later, no upper bound,
chat state kept instead of dropped, buffer stays lying at the end of the connection,
feature not announced, server obeys without an announcement, somebody not logged in
may set, client sends without an announcement, client does not repeat itself after
the rebuilding, client does not remember its state.

In the console: `/csi` shows the state, `/csi inactive` and `/csi active` report it.

---

### D62. Foreign numbers ✅ — OMEMO, stage 1 of 7: the crypto building blocks

OMEMO is no extension one builds in in one evening. XEP-0384 (version 0.9.1,
`urn:xmpp:omemo:2`) demands X3DH, the double ratchet, a protobuf wire format, PEP
distribution of the device list and bundles, a session store that survives a
restart, and a decision of trust for the human in front of it. That is seven stages;
here is the first, and it is the only one that gets by without XMPP.

**The substructure was there already.** BouncyCastle 2.6.2 hangs in the tree over
Hermod anyway — X25519 and Ed25519 therefore exist without choosing a new
dependency. .NET 10 does not have X25519: in `System.Security.Cryptography.dll` the
string does not appear a single time. The package now stands expressly in the
`.csproj` although it was already there transitively — whoever uses a transitive
dependency directly loses it at the moment at which the previous owner puts it down.

**One gap I had to fill myself, and the way there belongs written down.**
BouncyCastle does not give its `ScalarMultBase` for Ed25519 out; public are only
`Sign` and `Verify`, and both derive the scalar from a seed. XEdDSA however needs a
*given* scalar. The obvious way out — to create the nonce over `GeneratePublicKey`
from a random seed — is a trap: the scalar would then be **clamped**, that is, a
multiple of 8 in a fixed window, about four bits predictable. Exactly at that the
attack on biased nonces aims; a few hundred signatures suffice, and the identity key
falls. **A biased nonce is no blemish, but the usual way such keys are stolen.** So
the point arithmetic itself, with the complete formulas from RFC 8032, section 5.1.4
— and with the express note in the source that it is **not** hardened against
timing. For a client on the device of its user that is the right order of worries;
for a server it would be the wrong one, and it stands there so that nobody later
holds it to be settled.

**Checked it is against foreign numbers.** An encryption checks itself too easily:
whoever can decrypt what they have encrypted themselves has shown that they make the
same error twice. Force of proof have only published vectors — RFC 7748 (sections
5.2 and 6.1), RFC 8032 (section 7.1, three vectors, over the detour of the
Ed25519-own forming of the scalar), RFC 5869, RFC 4231, NIST SP 800-38A. To that a
point both curves name: the X25519 base point `u = 9` has to be the Ed25519 base
point after the conversion.

**The first run found two errors, and they are differently dangerous:**

- `Aes.Create().DecryptCbc(…)` decrypted with a **random** key — I had hung it on
  the object only at the encrypting. That fails always and comes out at once.
- In XEdDSA one computes on with `-k` when `kB` carries the sign bit. My negation
  ran out beyond the order of the group and yielded a negative number — and that
  hits **every second key**. A test with one created key would have been green in
  every second run. Against that there now stands one that goes through 32 keys
  *and counts afterwards that both signs occurred* — otherwise it checks half the
  way and does not say so.

**26 mutations, 23 struck down, three provably equivalent:**

- The check of the length of the signature — without it the foreign checker throws,
  and the exception becomes "invalid" anyway.
- The beginning of the loop at bit 254 instead of 253 — the scalar is reduced modulo
  the order of the group beforehand, the upper bits are always zero afterwards.
- The salt out of 32 zero bytes against 16 — HMAC pads every key below the length of
  a block with zeros, both yield the same value. The 32 stand there all the same,
  because the specification names them that way.

**One surviving mutation was a real hole and forced a test:** the info string of the
derivation could be set to `""` without anything failing — all tests checked the
structure of the 80 bytes, none their value. The error would never have come out in
this house: **two clients with the same wrong string understand each other
perfectly.** Only a foreign far side would get gibberish, and that does not exist
here. Now a second HKDF — the one of BouncyCastle instead of the one of the BCL —
recomputes the same 80 bytes, with the parameters from section 4.4 written down
literally.

That is at the same time the limit of this stage and of the whole series, and it
belongs said in advance: **against a real OMEMO client nothing is checked here.**
Prosody and ejabberd only carry OMEMO, they do not speak it; Conversations, Dino and
Gajim do not exist in the test setup. What remains are published vectors and
prescriptions written down literally — both check the agreement with the text, not
with reality.

---

### D63. Four handshakes ✅ — OMEMO, stage 2 of 7: X3DH

A session begins without both being there at the same time: Bob is offline, Alice
writes to him encrypted all the same. That works only because his server keeps his
keys in stock — **and with that the server is also the obvious attacker.** Exactly
against that stands the signature over the signed PreKey, and this is why a bundle
with a wrong signature breaks off here instead of reporting a warning: a session on
it would be worse than none, for it would look like an encrypted one.

**The four Diffie-Hellmans answer four different questions** — who writes (DH1), who
reads (DH2), is it fresh (DH3), and is this first message different from every other
(DH4). The fourth falls away when the stock of PreKeys is empty; that is expressly
provided for and costs exactly this one property. A refusal would be the poorer
answer — it would make an outage of reachability out of an empty stock.

**The error I made at the writing is the one this extension warns about most
loudly.** XEP-0384 transmits the IdentityKey *always* in Ed25519 form (section
5.3.2), the Diffie-Hellman however computes in Montgomery form. I gave the one
version to the method for the other — and got no error message: both are 32 valid
bytes, the conversion runs through, and out comes a key no signature fits. Now the
two ways are called `Verify` and `VerifyEdwards`. **A `Boolean isEdwards` would have
been invisible at the calling place, and the calling place is where one goes
wrong.**

**For the third time the same pattern at the mutations, and it is the pattern of
this whole undertaking:** the `0xFF` prefix, the info string and the order of the two
IdentityKeys in the associated data could all three be changed without a test saying
anything. The reason is always the same — **both sides compute with the same function
and still agree.** A test that checks "both get the same out" cannot find such a
thing in principle. The damage would occur only against a foreign client, and that
does not exist here.

Against that only one thing helps: **write the prescription down a second time
literally.** The derivation is now recomputed with a second HKDF, and the associated
data is not checked on "both the same" but on which half belongs to whom. Whoever
changes the value in the source has to change it twice — and sees in doing so that
they are leaving the specification.

19 mutations, all struck down: signature unchecked, DH1 and DH2 with swapped keys,
prefix gone, info string gone, associated data twisted (twice), changed signed
PreKey passed over, used-up PreKey accepted, PreKey not deleted at the taking out,
identifiers reused, changed key not signed anew, IdentityKey published in the wrong
form, signature checked against the wrong form.

**An unchecked assumption stands expressly in the source:** the signed PreKey is
signed in Montgomery form. Section 5.3.2 says only "the signed PreKey signature" and
leaves open which encoding is meant. Is the reading not right, then the check against
foreign clients fails at this one line — and there is no far side here at which that
could be decided.

---

### D64. Two ratchets, seven survivors ✅ — OMEMO, stage 3 of 7

The heart of the thing. The symmetric ratchet runs with every message and gives
**forward secrecy** — whoever steals today's state can no longer read yesterday.
The Diffie-Hellman ratchet runs at every change of direction and gives
**break-in recovery** — whoever has stolen the state loses it again as soon as the
two have written in both directions once.

**Errors are silent here, and this is why the tests look different.** A ratchet
that does not run on still encrypts perfectly — it just does it again and again
with the same key. A test that checks "there and back yields the plain text" would
pass even then. Checked is therefore additionally that ciphertexts *differ*, that
keys *disappear* and that a message in the wrong place is *refused*.

**And seven of twenty mutations survived the first run all the same.** That is the
most important finding of this series, for three of them were not merely questions
of interoperation but abolitions of the security:

- **`mk` and `ck` out of the same constant.** Then the message key is at the same
  time the next chain key: whoever reads along a single message computes the whole
  further chain. **Out of forward secrecy becomes its exact opposite.**
- **Root and chain out of the same half** of the 64 derived bytes. Then the root
  key is known as soon as a chain key is.
- **Salt and input material of the root chain swapped.**

The reason is always the same and by now the red thread of this undertaking:
**both sides compute with the same function and still agree.** At D62 and D63 that
cost only the understanding with foreign clients — here it costs the property for
whose sake the whole procedure exists.

The remedy is the same as twice before: **write the prescription down a second time
literally.** For that `DeriveRootChain`, `AdvanceChain` and `Material` are now
individually within reach and are held against a second HKDF.

**Two test errors of my own came to light in doing so, and both are more
instructive than the code:**

- `TheChainConstants_AreDistinct` **checked nothing at all.** It recomputed
  `HMAC(ck,0x01)` and `HMAC(ck,0x02)` in the test itself and established that they
  differ — about the source it said not a word. It would have passed even if the
  implementation had taken `0x01` both times. **A test that recomputes the
  prescription instead of asking the code is a doubling of the prescription and no
  check.**
- `ATamperedMessage_IsRefused` **poisoned itself.** Three cases one after another
  on the same pair of ratchets — but a *refused* message changes the state all the
  same: it was wound forward, a key is used up. The third case, the foreign
  associated data, would have struck the HMAC mutation down but threw for a quite
  different reason. Every case now gets a fresh pair.

**The upper bound of the skipped keys has delivered its own proof.** Without it the
test host crashed — not one test failed, the whole process died at a single message
with `n = 4000000000` and left a **crash dump of 32 GB** behind. Exactly that is the
attack: a stranger needs neither keys nor access, only this one number. The run
reported "passed, 4 of 13" in doing so — and that is the trap from D54 in its purest
form: **a run that reports four of thirteen tests is no passed run.** Looked up
where it died instead of believing the summary.

Incidentally the encoding of the message header has drawn itself forward although
it belongs to stage 4: the associated data of the encryption is
`ad ‖ OMEMOMessage.proto(header)` (section 4.3). With a provisional encoding the
ratchet would have been checked against something that is replaced later. Protocol
Buffers by hand, and the reason is not thrift: these bytes have to be **reproducible
bit for bit**, and a library that reorders fields or leaves defaults out would be no
help here but a source of errors nobody sees.

20 mutations, all struck down — six of them only after the tests had been improved,
and one through its killing the process.

---

### D65. Three bytes nobody would have seen ✅ — OMEMO, stage 4 of 7

The wire format: the three protobuf messages, the `<encrypted/>` element and the
SCE envelope from XEP-0420.

**The most important find came this time at the reading, not through a mutation.**
Section 4.3 says the HMAC runs over `ad ‖ OMEMOMessage.proto` — "after ciphertext is
added to the proto". In D64 the ciphertext hung **raw behind the header**; demanded
it is as field 4 *inside* the encoded message. The difference is three bytes, field
tag `22` and the length — and **both sides of this house would never have noticed
it.** Against a foreign client not a single checksum would have been right.

With that it is the same family for the fourth time: D62 the info string, D63 the
associated data, D64 the root chain, now the embedding. **All four have in common
that our own tests could not find them** — not because they were poor, but because a
test does not distinguish in principle between "right" and "equally wrong on both
sides" as long as both sides are the same code.

**Three decisions in the format:**

- **The HMAC stands outside the message.** Stood it inside, it would check itself
  along; this is why the envelope `OMEMOAuthenticatedMessage` — inside the message,
  outside its attestation.
- **`kex='false'` is not written.** Section 4.5 gives the attribute this default,
  and a written-out default travels along at every message to every device without
  ever meaning anything.
- **The key is looked up over the JID *and* the device id.** The id is a random
  number per device; two accounts can carry the same one. Whoever looked it up by
  that alone would under some circumstances take the entry of a foreign account and
  fail at a decryption whose reason they do not see.

At the SCE envelope the reasoning is more important than the code. **Encrypted is
not the text, but a whole stanza envelope.** Whoever encrypts only the `<body/>`
leaves chat states, receipts and notes of correction standing in plain text — the
content would be protected, the conversation not. The sender stands **inside** the
envelope, because outside it is changeable by anybody; without this comparison a
ciphertext could be intercepted and handed on under a foreign name. And the
`<rpad/>` is no decoration: without it the length of the ciphertext betrays the
length of the message, and at "yes" and "no" that is the whole content.

19 mutations, all struck down — **the two survivors of the first run were again
errors in my tests**, and both of the silent sort:

- The check of the length of the MAC could be removed without anything happening:
  my test case packed random bytes in as the inner message, and those failed at the
  protobuf reading already. **The test therefore passed for the wrong reason.** Now
  there stands an otherwise perfect message there — and a counter-check that fails
  if the case does not get through at all any more.
- The search for `kex='false'` in the emitted XML could **never** hold:
  `XElement.ToString` writes attributes with double quotation marks. The test always
  passed, even when the mutation wrote the default out. Asked is now the attribute
  itself.

Both are the same lesson as in D64: **a test that looks for a string in the output
text or produces an error case over a different error does not check what its name
claims.** Found it the mutation did, not the reading.

---

### D66. The server answers for somebody absent ✅ — OMEMO, stage 5 of 7

The first stage in four that checks XMPP again instead of cryptography — and thereby
the first at which a pass says more than a recomputed prescription.

**For that the test server has got PEP** (XEP-0163, as a subset: publish, fetch,
notify). Without that O5 would not have been checkable at all: Prosody and ejabberd
we reach only over S2S, never as our own home server, and our client speaks
exclusively WebSocket. What is missing stands in the source — no configuration of
nodes, no access models, no notifications filtered over XEP-0115.

**The most important decision: PEP is handled before the forwarding.** A request to
`bob@domain` looks like a request to Bob and would otherwise go to his session — then
a bundle would be fetchable only as long as Bob is online, and exactly for that PEP
does not exist. **The server answers as a stand-in for a human who is not there at
the moment**, and that is the whole promise of this stage.

**An old error came to light in doing so, and it did not lie in the new code.**
PubSub notifications were handled exclusively in `ProcessIq`. In practice they come
as `<message type='headline'/>` — half of it did not exist although the comment
beside it has always claimed "can come as message or iq". It came out only when with
OMEMO somebody was *dependent* on a notification for the first time; the same
half-wired corner as in D38.

21 mutations, all struck down — **six survived the first run, and five of them were
real gaps**, no equivalences:

- **An empty `<spk/>` got through.** Empty Base64 is valid Base64 and yields a field
  of zero bytes; further down an exception out of the curve arithmetic would have
  become of it, with a message that says to nobody that a bundle was unusable. Now
  the lengths are checked, where they count.
- **The item id `current` could be renamed** — for the fifth time the family "both
  sides use the same constant and still find each other".
- **The item id at the fetching could be passed over.** With one published device the
  same result; with two the sender gets the **wrong bundle** and encrypts for a
  telephone that is not reading along at all.
- **A refusal of the server counted as a success** — exactly the return value for
  whose sake these methods have one at all.
- An empty node was answered as an empty result instead of as `<item-not-found/>`.

**And a test error that carries a lesson of its own:** my test for "a foreign device
list sets off no re-entry" checked whether Alice's list stayed unchanged. That was
worthless — **the server refuses foreign nodes anyway**, so it stayed clean even
when Bob's client tried it. What has to be asked is whether the thing under test
sent something, not whether its neighbour fended it off. **A test that measures the
effect at the wrong place checks the wrong safeguard.**

Incidentally a nullable warning of the compiler caught a swapped parameter before
any test ran: a JID in the place of the error condition.

---

### D67. A run against a red baseline ✅ — OMEMO, stage 6 of 7

The session store. **Without it every reconnection is a breach of trust:** a new
IdentityKey means a new fingerprint, and every comparison any human has ever made is
thereby worthless. A client that creates new keys at every start looks to its
contacts like an attacker — every time.

The check is the same at every test: **restart and go on.** A store that lays down
and gives out again is not one yet — it has to lay down so much that the far side
notices nothing of the restart. Checked is therefore not whether the state looks the
same, but whether the conversation goes on.

**The replaced signed PreKey is now kept** — exactly one. That had been outstanding
since D63, expressly postponed because without a store it would have been a promise
nobody keeps. Every further kept key would take back a piece of what the change
exists for.

**The signature is taken along and not computed anew.** XEdDSA mixes randomness into
every one — the new one would look different from the published one, and the bundle
in the PEP node would be at odds with the device.

**A changed IdentityKey is reported and never taken over silently.** There are two
explanations for it — a newly set up device or somebody in between — and from outside
they cannot be told apart. The old note stays standing together with the decision of
trust; whoever overwrote it would make an unconfirmed identity out of a confirmed
one, and the warning would be gone after the first looking.

**An unreadable file throws instead of starting fresh.** The convenient way would be
the dangerous one here: out of a recoverable error of reading would become a silent
change of our own fingerprint, and the old file would be overwritten at the first
laying down.

## The actual find: a mutation run that measured nothing

**The first O6 mutation run reported twenty of twenty struck down — and was
worthless.** The change at the signed PreKey had broken an existing X3DH test that
held exactly the opposite fast ("every one except the current is refused"). This test
ran along in the mutation filter. **With that every run reported "error", whether the
mutation struck something down or not.**

It came out only because a single mutation was too conveniently dead for me — the
side file at the writing. Let it run singly: it survives. And three runs of the
*unchanged* baseline then showed the same failure three times.

That is the trap from D54 in a new shape. Back then a green run measured nothing
because tests skipped themselves; here a red run measured nothing because it was red
before already. **A mutation run without a green baseline cannot distinguish between
"my mutation was found" and "something was broken here before already".** The
baseline belongs checked before every batch, not assumed.

Measured anew against the green baseline: **20 mutations, 19 struck down.** Two of
the three survivors were real gaps and each forced a test — the replaced signed
PreKey did not survive the restart, and a session laid down twice was laid down
beside instead of replaced. The second case would have been the worst damage this
store can do: after a restart the ratchet would stand at an old state, and everything
since then would be unreadable for both sides, without a recognisable reason.

**The one real survivor, named instead of talked away:** the writing over a side file
can be replaced by a direct writing without a test saying anything. The difference
shows itself only at a crash **in the middle of the writing**, and that this suite
does not produce. It is thereby not equivalent, but unchecked — and that is a
difference that belongs written down here.

**And one thing stands there expressly instead of being replaced by a soothing
procedure:** the file is not encrypted. It contains the secret IdentityKey, all
PreKeys and every chain key; whoever reads it reads the conversations along. An
encryption with a key that lay beside it would be none — and one a human enters does
not exist in this application. A test holds it fast so that whoever changes it has to
change the remark along.

---

### D68. The first encrypted message ✅ — OMEMO, stage 7 of 7

Everything brought together: Alice switches on, writes, Bob reads. In between lie the
creation of keys, PEP publication, fetching of the bundle, X3DH, ratchet, protobuf,
SCE and the store — and the test touches none of them individually.

**The test is worth something only through what it excludes:** the plain text may
appear in no stanza the server has seen. To that a counter-check that an OMEMO stanza
went over the wire at all — without it it would pass even if nothing were sent.

**Three decisions at the wiring:**

- **A device without a fetchable bundle is skipped and named.** Not to send would
  make a human unreachable through a single broken device. To send unencrypted would
  be the worst of the three answers: the sender then believes they have encrypted —
  and whoever makes a bundle unreachable gets the plain text.
- **Without OMEMO switched on it throws.** An exception is loud, a message sent
  unencrypted is not.
- **Blind trust before verification as the default**, with a reason: a procedure that
  demands a comparison of fingerprints before the first message is not used — and
  unused encryption protects nobody.

## The weakest mutation run of the series

**Eight of fourteen survived the first pass** — by far the poorest result of these
seven stages. The reason is instructive: the end-to-end tests are **broad but blunt**.
They check that it works, not why. A conversation between two clients runs through
even when half the care is missing.

Six of the eight were real gaps, and each forced a test:

- **Two messages one after another without an answer in between.** In an exchange a
  missing laying down of the session does not come out — the decrypting of the answer
  lays it down anyway. Only two messages in a row show whether the *sending* keeps
  its progress.
- **Our own second device reads along, the sending one does not.** Both hang on the
  same line, and the mutations got through in both directions.
- **The sender stands in the envelope** — and is compared. As long as the information
  was only carried along and not passed as far as the caller, the check could not be
  shown.
- Used-up PreKey at once in the store, a changed IdentityKey stops the message, and
  the switching on adds to the device list instead of overwriting it.

**Two finds no mutation run brought out, but the new tests themselves:**

- **OMEMO messages arriving over carbons were not decrypted.** Exactly like that a
  second device of our own sees what the first has written — the key entry was there,
  the message arrived, and nobody looked at it, because it sits in the `<forwarded/>`.
  The same family as "only direct children" from D59, D60 and D65, only the other way
  round: there one may **not** look in, here one **has to**.
- My own test grabbed the wrong stanza: the first with `urn:xmpp:omemo:2` is a PEP
  publication and no message.

**One test had to take a detour, and the reason belongs written down.** "The
switching on adds to the device list" cannot be checked with two real clients: does
the second device displace the first, then the first notices the PEP notification and
enters itself again at once (D66) — the end state is right again, and the test sees
nothing. Now there stands an entry there for a device **that does not exist at all**:
it cannot defend itself, and thereby what the switching on does stays visible.

**The last survivor demanded really building the attack.** Alice writes to Bob and
Mallory at the same time; Mallory hands the same `<encrypted/>` stanza on to Bob
unchanged, under her own name. Bob's entry is untouched, the ratchet step works out,
the checksum is right — **everything cryptographically perfect**. Only inside it says
"from Alice" and outside "from Mallory". Exactly for that the associated data from
XEP-0420 exists, and only this test shows it.

14 mutations, all struck down — six of them only after the sharpening.

**What this series cannot do now stands in the README:** checked against no foreign
OMEMO client; the session store unencrypted; the point arithmetic not hardened
against timing; no MUC and thereby no group encryption; no schedule for the change of
the signed PreKey.

---

### D69. A far side nobody here wrote ✅ — OMEMO against the reference

Seven stages long the same limit stood in the README: **checked against no foreign
client.** And seven times the finding was the same — the info string (D62), the
associated data (D63), the root chain (D64), the embedding of the ciphertext (D65),
the item id (D66). **Every time two clients of this house would have understood each
other perfectly and not a single foreign one.**

The reason is no negligence but a property of the arrangement: **are both sides the
same code, then they agree even when both compute equally wrongly.** A test cannot
distinguish that in principle.

Now the far side exists: **python-omemo (Syndace)**, the reference implementation for
`urn:xmpp:omemo:2` — the same version we speak. And in both directions at that:

- **It accepts our bundle.** In doing so it checks our signature over the signed
  PreKey with its own idea of what it goes over. **With that the unchecked assumption
  from D63 is decided** — signed in Montgomery form, and the reading is right.
- **We read what it writes.** Checked in one go: encoding of the bundle, order of the
  four Diffie-Hellmans, info string of X3DH, `0xFF` prefix, associated data out of
  both IdentityKeys, beginning of the ratchet, info strings of the root chain and the
  message key, the constants `0x01`/`0x02`, protobuf field numbers, embedding of the
  ciphertext, truncation of the HMAC, derivation of the payload.
- **It reads what we write.** The direction that decides whether anybody can read us
  — and the one most easily forgotten, because its staying out looks like silence:
  whoever never gets an answer does not know whether nobody wanted to write or nobody
  could read.

**Every single point of this list was previously a surviving mutation or a find at
the reading.** Three tests would have found all five.

## Without changing anything on the system

`sudo` demands a password, and that I do not enter. So differently: wheels are zip
files. Eleven packages fetched and unpacked, `PYTHONPATH` in front of it — **no pip,
no venv, no sudo.** For a test setup that is even better than an installation:
reproducible, and nothing stays behind. The script comes with it
(`Oracle/fetch_oracle.py`).

Two stumbling blocks along the way, both held fast: **`cffi` belongs to it**, even if
it does not look like it — without it XEdDSA does not find its native library and
falls back on a variant that expects a browser. And **pydantic pins `pydantic-core`
exactly**; whoever takes the newest of every package gets two that do not fit
together. That is the work pip otherwise does.

The tests **skip themselves** when the oracle is not there — like the ones against
Prosody and ejabberd. A run without WSL is not to be red, only to say less.

## What is not checked even now

And that belongs there just as clearly as the result: the **SCE envelope** stays
outside — python-omemo leaves it to the application, and an envelope I built in the
oracle myself would be no foreign check, but the same assumption twice. Just as
little checked: the `<encrypted/>` element, the PEP nodes, a conversation over
several messages — and a real client over a real connection all the less.

---

### D70. A confirmation that has an effect ✅ — the server learns subscriptions

The occasion is the question about the outgoing correlation (a point under
"optional", since D38). Before a client can learn to evaluate answers, there have to
be answers that say something: **this server said `<service-unavailable/>` to every
`subscribe`** — it did not know the request. Whoever knows only refusals cannot show
that they read a confirmation rightly.

So the server first. XEP-0060, sections 6.1 and 6.2: `<subscribe/>` and
`<unsubscribe/>` with a `subid`, with the three refusals of the XEP —
`<item-not-found/>` for a node that does not exist, `<invalid-jid/>` when somebody
wants to sign another up, `<not-subscribed/>` and `<invalid-subid/>` at the
cancelling.

**And with an effect, not merely with an answer.** A subscription that takes effect
nowhere would be exactly the promise without backing for which an event never set off
was struck in D57. Until now a PEP notification was got by whoever got presence
anyway — with that "to subscribe" was only another word for "to stand in the roster",
and for a foreign node there was no way at all. Now the reports go to **one** list out
of both sources; whoever comes into question over both gets them once all the same.

The sharpest of the new checks is the one on the `jid`, and in both directions at
that: **to create** a foreign subscription is a nuisance — somebody would get reports
they never ordered, from a node whose name they do not know. **To end** a foreign one
is a deprivation: the one concerned would get nothing more and would not notice it,
for a staying out looks like quiet.

Exactly this second check was unchecked at first: **one of fourteen mutations
survived**, the removed JID check at the cancelling. The added test checks both — the
refusal *and* that Carol's subscription still carries afterwards. To check only the
refusal would let an implementation through that first signs off and then complains.

Twelve tests, fourteen mutations, all struck down. Full run: 962 passed, 7 skipped.

**What the server still cannot do** and what the client thereby never gets to see:
several simultaneous subscriptions of the same JID to the same node — that is what
the `subid` exists for in the first place. It is given out and checked all the same,
for it names a subscription unambiguously; only the case that makes it indispensable
does not occur here.

---

### D71. First the answer, then the bookkeeping ✅ — the outgoing correlation

The point had stood under "optional" since D38, and the error was the same the whole
time: `PubSubSubscribeAsync` sent the request off and entered the subscription **in
the same line**. A refused one afterwards stood there as an existing one, and the
caller never learned it.

**It is the same sort of error as the five from the OMEMO series, only without
cryptography: a claim about something nobody has looked up.** It does not come out
for a long time, because in the good case it is right.

Now each of the six requests goes over `SendIqAsync`, each with an id of its own —
up to here all `subscribe` carried the same fixed `pubsub-sub`, which was without
consequence as long as nobody assigned anything, and at the first assigning would
have supplied the second request with the answer to the first. Entered it is after
the `result`, deleted likewise: **whoever deletes the entry before the answer makes
the same error the other way round** and discards the reports of a subscription that
still exists.

Of the result there remains what only the service knows: the `subid`. It goes along
at the cancelling — prescribed it is only at several subscriptions to the same node,
but it names the one unambiguously as well.

`PubSubGetItemsAsync` had the same illness in its clearest form: it sent the request
off and was finished. The answer arrived, belonged to nobody and fell out of the
receiving — **the items it was about nobody ever saw.** Now it gives them back.

## A subscription that brought nothing in

In doing so the find of this stage came out: **the protection against spoofing
discarded every PEP report.** It compared the sender with the PubSub service of the
domain — a PEP report however comes under XEP-0163 from the account itself. It never
came out because up to this point nobody had a subscription whose reports anybody
expected; OMEMO goes its own way.

A confirmed subscription now additionally allows the one at whom it exists — **and
for its node at that, not in general.** Whoever has subscribed to the weather node at
Bob has not allowed Bob to send reports about every other one one might think of.
Exactly for that the address in the bookkeeping is the one that was *asked*, and not
the `from` of the answer: otherwise a far side could declare itself the source.

## Three mutations that uncovered a coincidence

Of fifteen mutations three survived, and all three pointed at the same gap:
**answers a well-behaved server does not give.** A `result` without a confirmation, a
confirmation without a node, a state this client does not know. Against our own
server such a thing never comes — the refusal therefore hung not on a decision but on
there happening to be no confirmation in an error answer.

Checkable they became over a test switch: `AnswerPepRequests` lets the server keep
silent so that the test can play the service itself — like `AnswerPings` for
XEP-0199. It carries at the same time the case one most easily handles wrongly,
because it does not report itself: **silence is no confirmation.**

Seventeen tests, fifteen mutations, all struck down. Full run: 977 passed, 7 skipped.

---

### D72. What the subid exists for ✅ — several subscriptions to the same node

At the end of D71 the limit stood in the README: several simultaneous
subscriptions of the same JID to the same node — **the case the `subid` exists for
in the first place** — are not implemented. Until then a second `subscribe` gave
the same id back, and with that the id was decoration: where there are never two,
it names nothing the node does not name as well.

**The case is not invented.** It arises of itself when a client restarts and
subscribes again without knowing its old id. Afterwards the service has two, and
from then on every cancelling without an id is ambiguous — the client from D71 can
land exactly there.

Now every `subscribe` is a subscription of its own with an id of its own. Three
things follow from that, and each of them is a decision that could have turned out
differently:

- **Cancelling without an id is refused when there are several** —
  `<bad-request/>` with `<subid-required/>` (section 6.2.3.1). To choose one would
  be the convenient answer and the wrong one: the service would perhaps end the
  other and confirm to the sender that it had been theirs.
- **Delivered is per subscription**, not per subscriber, and every delivery names
  its subscription in the SHIM header `SubID` (section 12.20).
- **Express beats incidental.** Whoever has subscribed to the node does not get the
  report additionally over the presence — otherwise the number of deliveries would
  hang on whether somebody also happens to stand in the roster. And the presence
  delivery carries no id, for there is none: an invented one would be worse than
  none, the recipient could afterwards want to cancel what was never ordered.

A test of the previous stage claimed the opposite
(`SubscribingTwice_KeepsOneSubscription`) and is replaced. That had not been wrong
— a service may proceed that way — but it was the version without the thing.

**What is still missing**, and it is the reason two subscriptions otherwise differ
at all: the configuration per subscription (section 6.3). Without it a second
brings in nothing but a second delivery. The server has to answer rightly all the
same when there is one — that is the whole point of this stage.

Fifteen tests, ten mutations, all struck down. Full run: 980 passed, 7 skipped.

---

### D73. Two subscriptions nobody confuses ✅ — the id on the client side

The other side to D72, and it had an error of its own: **the client held exactly
one subscription per node**, and a second overwrote the first. With that its id was
gone — and gone means here more than "forgotten": it could **never be cancelled
again**, for the service demands an id when there are several, and nobody knew it
any more.

Now there stands a list per node. From that follows the behaviour that matters: **at
several and without an id the client does not ask in the first place.** The service
would refuse it with `<subid-required/>`, the client knows that itself — and what it
does not do is more important than what it does: choose one. That would perhaps end
the wrong one, and the caller would hold it to be the one meant.

An id that does not stand here goes out all the same when the caller names it:
another device of the same account can hold a subscription this client knows nothing
about. The bookkeeping is our own view and not the truth about the service.

Incoming the client now reads the SHIM header `SubID` and hangs it on the event. It
stands **beside** the `event` and not in it, and that is no formality: it says
something about the delivery, not about the event. The same publication arrives twice
at two subscriptions — then this header is the only thing in which the two reports
differ.

A test holds fast what easily gets lost: **after the last cancelling the sender is a
stranger again.** The permission of the protection against spoofing hangs on the
bookkeeping; would an empty remainder stay standing there, the permission would stay
as well, and the protection would be permanently open for this node. Exactly that was
one of the eight mutations.

The console can now do `/pubsub subs` — at several subscriptions to the same node
the id is the only thing that distinguishes them, and whoever wants to cancel has to
be able to look it up.

Twenty-two tests, eight mutations, all struck down. Full run: 985 passed, 7 skipped.

---

### D74. One field, and that is the statement ✅ — configuration per subscription

The last open point from D72: **the configuration per subscription** (XEP-0060,
section 6.3) — the reason two subscriptions of the same JID to the same node can
differ at all. Up to here two subscriptions were two identical things, and the second
brought in nothing but a second delivery. Now the `subid` is not only an id but **the
address of a setting**.

**The form has exactly one field: `pubsub#deliver`.** XEP-0060 knows a dozen others —
digests, expiry deadlines, depth, presence filters. What this server cannot do it
does not offer either: a form with `pubsub#digest` in it that then has no effect
would be a promise without backing, and one the subscriber cannot check at that — **a
digest that stays out looks like quiet.**

For the same reason a field that did not stand in the offer is **refused instead of
passed over**. That is stricter than XEP-0004 demands: whoever swallows the unknown
silently leaves the sender in the belief that their setting holds. A refusal one can
read, an effect that stays out one cannot.

Three decisions that could have turned out differently:

- **A silenced subscription does not fall back on the presence delivery.** Whoever
  has said that they want to get nothing gets nothing — even when they happen to
  stand in the roster. Anything else would mean undermining an express setting over
  a second way.
- **A `set` without a form is refused**, instead of the defaults being put in. Out of
  an incomplete request would otherwise become a change nobody demanded — and it
  would hit of all people the one who had just set something else.
- **If the id is missing at several, the error is a different one than at the
  cancelling**: `<not-acceptable/>` instead of `<bad-request/>` (sections 6.3.3
  against 6.2.3.1). That is no arbitrariness of the XEP — there the request is
  incomplete, here it is in order and only not answerable in this situation. An
  implementation that treats both places alike has not read one of them. This is why
  the common lookup delivers the **finding** and not the answer.

The JID check now stands at three places, and the third is the quietest: **whoever
were allowed to configure foreign subscriptions could switch them off silently.** The
subscription would stay standing — only nothing would arrive any more, and the one
concerned would find nothing conspicuous in their own list.

Twenty-six tests, eleven mutations, all struck down. Full run: 996 passed, 7 skipped
— and with that the suite has passed the thousand.

---

### D75. Strict at obeying, lenient at reading ✅ — the setting on the client side

The other side to D74, and it brought a distinction along that stood nowhere before:
**the same form is read differently in two directions.**

- A **sent** form is an *instruction*. A field in it that nobody offered is refused —
  one passed over would be a discarded instruction the sender learns nothing about.
- An **offered** form is a piece of *information*. A field in it this client cannot
  set is passed over — whoever failed at that could speak with no real service, for
  that one offers a dozen.

That is no contradiction, but the direction. It also has a limit, and a surviving
mutation showed it: **an offer that does not name the delivery at all says nothing
about it** — to put the default in would mean inventing it. The same one level
higher, likewise found by a mutation: a `result` without a form is no information
about the settings. To conclude from the staying out of an error to a state is the
most convenient way of imagining something — and here especially delicate, because
the default says "is delivered": the client would hold a silenced subscription to be
a loud one.

Noted is only what the service has confirmed — the same error as in D71, only one
level deeper. And the note hits **the named subscription**, not the node: a third
surviving mutation showed that the error would be mute, for the service set the right
one and only our own bookkeeping showed a state afterwards that does not exist.

`null` means in this bookkeeping **"not asked" and not "default"**. Asked it is even
when something stands there already: another device of the same account can have
changed the same subscription in the meantime, and then our own entry would be a
memory and no information.

The choice of the subscription meant is now shared by cancelling and configuring —
the same rule, one place: **at several and without an id it does not ask in the first
place.**

Twenty-nine tests, fourteen mutations, all struck down. Full run: 1003 passed, 7
skipped.

---

### D76. A node before anything stands in it ✅ — creating and configuring

Until now "the node exists" meant the same as "something stands in it". That sounded
harmless and was not: **the creating was without consequence** — the client could
send `<create/>` and got `<service-unavailable/>` —, and a node without a store would
never have been subscribable at all.

Now there are the two separately: the settings of a node and its content. A created
node exists before anything stands in it.

**Three fields, and each does something** (XEP-0060 knows two dozen):

- `pubsub#max_items` — what the node keeps. A smaller bound holds **at once** and
  not only at the next publishing: whoever sets it does not want so many kept, and on
  a node in which nothing ever appears again everything would otherwise stay lying.
- `pubsub#persist_items` — keep or only report. A node without a store still reports;
  whoever was not listening has missed it.
- `pubsub#access_model` — who gets at the items. **Stored but not yet enforced**;
  that is K8, and until then it stands so in the README.

Offered is only what has an effect. At an access model a promise without backing
would be the dearest: **whoever sets `whitelist` and gets `open` believes their items
protected and has published them.** This is why this server knows `open` and
`presence` — and refuses everything else instead of kindly shortening it to `open`. A
mutation that did exactly that was struck down.

A partial form changes only what stands in it (section 8.2.4). To fill the missing
fields with the default would be the obvious shortcut and a silent change of what
nobody asked for — for that too there was a mutation.

And `max_items=0` is no formal error but a trap: a node that may keep nothing would
look like one nobody writes into.

Incidentally a small common building block for XEP-0004 arose (`DataForm`): two forms
build the same fields and read the same truth value — to write the same thing twice
means changing it once and forgetting it once. A model of forms it expressly is not.

Thirty-nine tests, fourteen mutations, all struck down. Full run: 1016 passed, 7
skipped.

---

### D77. A condition nobody has read since D66 ✅ — access model and publish-options

Two things that belong together: the access model from D76 was **stored and without
effect** — exactly the sort of promise this whole series argues against. And the
conditions OMEMO has sent along with every publication since D66 **nobody has ever
looked at**.

The second is the quieter error. The client demanded an open node for its bundle, got
a `result` and was allowed to assume it was fetchable. A `result` to a request with
conditions means "conditions fulfilled" — there just never were any. XEP-0384,
section 5.2 demands the open model for a concrete reason: **whoever wants to write
encrypted has to be able to read the bundle, and that is in case of doubt somebody who
stands in no roster.**

Now both have an effect. `presence` shuts out whoever may not see the presence of the
owner — at the fetching as at the subscribing, with `<not-authorized/>` and
`<presence-subscription-required/>`. The owner always gets at their node; they are no
presence subscriber at themselves, and a model that shut them out would not deserve
the name.

**A condition and a setting are not the same**, and the difference lies in a `null`:
it means "that is not asked about" and not "default". Whoever confuses the two refuses
a publication because the node deviates from the default in a point the sender never
said anything about. That was the only surviving mutation, and the added test checks
exactly this sentence.

An unfulfilled condition holds the publication up **entirely**: a service that refused
the condition and laid the item down all the same would have done the opposite of what
conditions exist for.

Honestly said with it: the model betrays that the node exists — whoever has no access
gets `<not-authorized/>` and not `<item-not-found/>`. That is how the XEP provides for
it, and it stays a piece of information: for a node whose mere existence would be a
secret, `presence` is the wrong means.

Forty-eight tests, eleven mutations, all struck down. Full run: 1025 passed, 7
skipped.

---

### D78. Creating and setting in one go ✅ — the nodes on the client side

The client side of D76/D77, and it has a point of its own: **`<create/>` and
`<configure/>` go out together.** Two steps would have a gap — the node would stand
open between the creating and the setting, and whoever asks in this time gets. XEP-0060,
section 8.1.3 does not provide for that without a reason.

Otherwise the same rules as in D75, and that is the point: they were not invented for
the settings of subscriptions, but for forms in general. A `result` without a form is
no information — here the default would be especially misleading, for it says `open`,
and the client would show a protected node as an open one. A `type='error'` stays a
refusal even when a complete form stands in it; that was the only surviving mutation,
and the test for it is word for word the same thought as in D71.

The console builds on the **state it has read** at the changing of the access and not
on the default. Otherwise a `/pubsub access` would incidentally reset the store and
the number of items — a change nobody asked for, and the quietest way of losing one's
own configuration.

Thirty-four tests, eight mutations, all struck down. Full run: 1030 passed, 7 skipped.

With that the PubSub series (D70–D78) is closed. **What is still missing of
XEP-0060**, and it stands so in the README: collective queries (`<subscriptions/>`,
`<affiliations/>`), the deleting and emptying of nodes, `<retract/>`, the procedures
of approval behind `authorize`, and the access models `roster` and `whitelist`.

---

### D79. The question nobody can answer for themselves ✅ — `<subscriptions/>`

XEP-0060, section 5.6: one request, and all our own subscriptions stand there —
across all nodes, with node, id and state; on request narrowed to one node.

**The occasion is a hole the last stages made themselves.** The `PubSubManager` is
created in `InitialiseManagers`, and that runs at every building of a connection —
only the stream management manager survives a reconnect, expressly and with a comment.
Afterwards the bookkeeping is empty, the subscriptions however are not: they stand at
the account and outlast. The client therefore knows not a single `subid` any more, and
since D72 the service refuses an `unsubscribe` without an id as soon as there are
several. Whoever then subscribes anew has two and can end none of them.

That is exactly the fix I gave as the reason for D72 ("a client restarts and
subscribes again") — **without noticing that our own client runs into it at every
break.**

The sharpest rule stands in one sentence: **enumerated are the subscriptions of the
one asking, never those of another.** That is no question of interpretation — whoever
were allowed to enumerate foreign ones would learn who is interested in what. A piece
of information about humans, not about nodes.

And no subscriptions are an empty list and no error: the question was answerable, the
answer reads "none". An error would mean something else — that the question could not
be put —, and a client would afterwards have to guess what it was down to.

Fifty-three tests, seven mutations, all struck down. Full run: 1035 passed, 7 skipped.

---

### D80. Back to the ids ✅ — the collective query on the client side

The other side to D79, and with it the fix from D72 is resolvable: the client fetches
its subscriptions from the service and knows afterwards again what it holds. **One
test spans the whole arc** — create two subscriptions, let the connection break,
check that the bookkeeping really is empty (otherwise it would check nothing), fetch,
and cancel with the id found again.

Three distinctions, each forced by a surviving mutation:

- **An empty enumeration is something other than a missing one.** Empty means "you
  have none" and empties the bookkeeping rightly; missing means "about that nothing
  stands here". To equate the two costs the whole bookkeeping — the ids would be gone
  although the subscriptions exist.
- **An enumeration holds for its service**, not for all. To conclude from the silence
  of the one to the end of the subscriptions at the other would be a loss without an
  occasion. Likewise at the narrowing to one node: what was not asked about stays
  standing.
- **What is enumerated is not always a subscription.** Section 5.6 names every state,
  `pending` as well. Our own server always says `subscribed`; a foreign one with a
  procedure of approval does not — and then an applied-for subscription would stand
  there as an existing one. The same error as in D71, only carried in over the
  collective query.

**Of itself nothing happens.** A client that spoke to a PubSub service unasked at
every building of a connection would send a request for a feature most never use — and
against an address that possibly does not exist at all. The console has two commands
for that instead of one: `subs` shows what this client believes it knows, `sync` asks
the service. Those are two different questions, and this series has worked at telling
them apart for nine stages.

Forty-one tests, nine mutations, all struck down. Full run: 1042 passed, 7 skipped.

**What remains of the collective queries**: `<affiliations/>` (section 5.7) and the
owner's view of the subscribers of a node (section 8.8). The first would be almost
empty today — this server knows no affiliations, a PEP node belongs to its account and
all others have nothing. It is worth it only when `publisher`, `member` and `outcast`
really decide something at the publishing and subscribing; before that one would set a
role nobody checks.

---

### D81. Roles that decide something ✅ — affiliations

In D80 it stood that `<affiliations/>` is worth it only when `publisher`, `member` and
`outcast` really decide something at the publishing and subscribing. So not the
enumeration first, but what it enumerates:

- **`publisher`** may write into a foreign node. The report comes **from the owner**
  all the same — came it from the one writing, it would be a false statement about the
  origin, and the protection against spoofing of the recipient would be right to
  discard it.
- **`outcast`** gets at no node, however open it stands, **and loses existing
  subscriptions** (section 8.9.4). To hinder them only at new ones would mean making
  the exclusion depend on the chance of whether they were there before.
- **`member`** decides nothing yet — that is K13, and until then it stands so in the
  README. The role is offered all the same, because it could otherwise not be given
  out before the access model needs it.

**The owner is no entry but the account.** They stand in the list without anybody
having entered them, and cannot be re-entered: whoever could do that could take their
own account away from another.

Two refusals instead of one, because they say different things: `<not-authorized/>`
means "this node does not stand open to you" and names the way in with
`<presence-subscription-required/>`; `<forbidden/>` for somebody excluded says "not
you", and there is no way. To send them onto a presence request that will change
nothing would be a piece of false information.

## Three mutations against code that decided nothing

They survived not because tests were missing, but because there were **two ways to the
same decision** at three places:

- The recognition of the owner in `PepAffiliationOf` was used nowhere — the publishing
  compared JIDs instead. Now it asks after the role, and the rule stands once instead
  of twice: **write may whoever owns or whoever the owner has allowed it.**
- The exclusion was checked in `MayAccessPepNode` <i>and</i> in the choice of the
  error. The second check decides, so the first is gone.
- And the specially written check "somebody publishing creates no nodes" was
  unreachable: **at a node that does not exist nobody has a role**, the refusal comes
  from the check of the role already. The test for it now checks the rule behind it —
  a role belongs to a node and not to an account.

Sixty-four tests, fifteen mutations, all struck down. Full run: 1053 passed, 7 skipped.

---

### D82. A list does not arise incidentally ✅ — `whitelist`

The third access model, and the only reason this stage exists: **`member` decided
nothing up to here.** The role was givable and without consequence — noted expressly
that way in D81 so that it can be given out before the model needs it. Now it needs
it.

The difference to `presence` is the point: **presence authorisation arises
incidentally.** Somebody takes a contact on, and already they see more. A list does not
arise incidentally — on it stands only whoever the owner has expressly put on it. The
test holds that fast by Carol being a contact and staying outside all the same.

Two decisions that could have turned out differently:

- **A `publisher` stands on the list as well.** Anything else would be a role one can
  use only together with a second, and the owner would have to think at every one
  publishing of additionally making them a member.
- **The exclusion stands above the model.** Somebody excluded whom another puts on the
  list by mistake stays outside — otherwise the exclusion would depend on the order in
  which two instructions came.

Incidentally cleared up: the access model was read and written at **four places** —
node form there, node form back, conditions of a publication, check at the server.
Four places that keep the same list keep it differently at some point, and the one
that does not know a model lets it through silently as `open`. Now there is one.

A test from D76 had to be rewritten: it used `whitelist` as an example of a model not
offered. It now checks `authorize` — the procedure of approval behind it is still
missing, and that is why it is refused.

Sixty-eight tests, seven mutations, all struck down. Full run: 1057 passed, 7 skipped.

---

### D83. The same place for the third time ✅ — roles on the client side

Give out, look up, let take effect — the client side of D81/D82. Three questions that
belong told apart: **what have I given out** (section 8.9.1), **what am I elsewhere**
(5.7), and may I do what the role promises.

Both lists look the same and are read by one place; they differ in the namespace and
in whether the entry names a node or a JID. Two mutations checked exactly this
confusion.

**An entry with an unknown role lets the whole list fail**, instead of being missing
silently. A list from which single lines disappear is worse than none: whoever looks at
it holds somebody to be without rights who is not — and possibly takes from them the
role they believed they had as well.

And the surviving mutation was the same one for the third time: **a `type='error'`
stays a refusal even when a complete list stands in it.** Without the check on the type
the refusal would hang on there happening to be no list in an error answer. Here the
confusion would be especially unpleasant — the client would show a list of roles it
may not see, and the owner would learn from it that their node stands more open than it
does.

At the writing of the tests a trap of my own avoided: `Assert.Multiple` takes an
`Action`. An `async` lambda in it would run on as `async void`, and the assurances
would possibly fall after the block — that is, nowhere. First await, then check.

Forty-five tests, seven mutations, all struck down. Full run: 1061 passed, 7 skipped.

With that the roles are finished (D81–D83) and of XEP-0060 there remains: the owner's
view of the **subscribers** of a node (section 8.8), the deleting and emptying of
nodes, `<retract/>`, as well as the access models `authorize` and `roster` — for which
a procedure of approval and roster groups as a rule of access would be needed.

---

### D84. Who hangs on my node ✅ — the owner's view of the subscribers

In D79 it stood about the collective query: "whoever were allowed to enumerate
foreign ones would learn who is interested in what — a piece of information about
humans, not about nodes." Now the server does exactly that, and it is no
climb-down but a different question. **Section 5.6 asks "where does this human hang
everywhere", section 8.8 asks "who hangs on my node".** The first is a profile of
interests and goes over all nodes of a service; the second is a piece of information
about one node — and whoever does not get it is the one from whom all the recipients
have their data. To withhold the list of recipients from them would mean making them
responsible for a distribution they may not see.

**The id is no decoration here.** Since D72 the same JID can be subscribed several
times; without a `subid` it would stand there twice alike, and the owner could
distinguish none of their subscriptions from the other — so could end none of them
singly either.

Three decisions:

- **The owner may take away, not give out.** Section 8.8.2 lets them sign somebody
  up as well; this server does not. To enter somebody who has not asked is exactly
  what section 6.1.3.1 prevents on the other side, and that it is one's own node
  changes nothing for the one whose mailbox fills up. Without a procedure of approval
  there would be nothing about it that had been a question beforehand either.
- **Without an id all of them go** — no contradiction to section 6.2.3.1. There the
  *subscriber* has to say which one they mean, because the others are to stay theirs.
  Here the *owner* means the human and not the bookkeeping: to leave one standing
  would mean carrying the instruction out by half, and the one removed would go on
  getting everything.
- **What nobody finds is not ended but refused.** To let a `none` for somebody who
  has not subscribed at all hold silently would again be the report about something
  nobody has looked up — a typing error in the JID, and the owner would hold somebody
  to be removed who goes on getting everything.

A `subscribed` for an *existing* subscription holds all the same: it is no
instruction but a confirmation. **A list that cannot be sent back unchanged would be
no state, but a form.**

And the lesson from D83 drawn beforehand this time instead of afterwards: the block
for the owner checked ownership and node at **every** instruction singly — with the
subscribers it would have become the third copy of the same decision. Now the
preamble stands once in front of it, and whoever loosens it loosens it visibly for
all or not at all.

**What is still missing here:** the one removed learns nothing of it. They wait for
reports that come no more — and that is exactly the state
`PubSubSubscriptionState` has described as the worse one since D71. Section 8.8.4
provides a message for it; it is D85.

Eighty-one tests, fourteen mutations, all struck down. Full run: 1074 passed, 7
skipped.

---

### D85. A report about what has happened ✅ — the removal

The hole from D84 closed: whoever was removed waited for reports that come no more.
**That is the worse of the two mistakes** — so it has stood in
`PubSubSubscriptionState` since D71: whoever wrongly holds themselves to be not
subscribed asks once more; whoever wrongly holds themselves to be subscribed waits
for something that never comes.

**One report per extinguished subscription, not per instruction.** A `none` without
an id ends all subscriptions of a JID; came only one report on that, the recipient
would know of one id that it is extinguished and of the other nothing. This is why
the server does not report what was written down for it, but what it has actually
removed — a refused instruction unsubscribes nothing.

**The exclusion reports itself as well**, for it ends subscriptions (section 8.9.4).
It does not name its own cause in doing so: what the one excluded *is* at this node
is none of their business — that they no longer get it, is. Two different pieces of
information, and the server owes them only the second.

For that `SetPepAffiliation` had to be able to say what the exclusion had cost. The
information belongs where the removing happens: to gather it beforehand oneself would
mean answering the same question twice — and the second answer would be the less
exact one, because something can come in between the looking up and the setting. Both
ways to the ending now lead through the same method; two places that end
subscriptions end them differently at some point.

**A `headline` and thereby nothing for the store** (XEP-0160). Whoever is offline
does not learn it — just as they do not get the publications they miss. The
information stays reachable all the same, and that is the reason D79/D80 came before:
section 5.6 tells them at the next connecting what they still have. **A kept report
would be the poorer information**, for it describes a state of back then.

Eighty-nine tests, eight mutations, all struck down. Full run: 1082 passed, 7
skipped.

---

### D86. Two enumerations confusingly alike ✅ — the client side

The client side of D84/D85. `<subscriptions/>` means both: "where do I hang
everywhere" (section 5.6) and "who hangs on my node" (8.8.1). The same element name,
the same build, and the entry names once a node and once a JID — **to be
distinguished they are by the namespace alone.** Three mutations checked exactly this
confusion; it is the same trap as at the roles in D83, only with an element name one
more easily holds to be the same.

**The state is read strictly here, and in our own promise not.** That looks like an
inconsistency and is the point: there an unknown name as "not subscribed" is the
careful assumption — whoever wrongly holds themselves to be not subscribed asks once
more. Here the same leniency would be the opposite of careful: the owner would hold a
subscriber the service carries to be absent, and would possibly remove another one in
their place. An unreadable entry therefore lets the whole list fail.

**The client can remove and not sign up**, although section 8.8.2 allows both — the
same decision as in the server, and for the same reason. A client that can sign
another up unasked needs no name in `PubSubBuilder` for it: whoever wants that writes
it down and says what they are doing.

To that the counter-check at the entrance: a `<subscription/>` report with
`subscription='subscribed'` is **not** entered. A promise comes on a request; whoever
accepted it unasked could be signed up by a service. With that both sides refuse the
same thing.

The node of a removal had to be taken into `NodeOf`, and not only so that it arrives:
**on this node the check of the sender hangs.** A report whose node stays empty there
counts as a report about the node `""` — which nobody has subscribed to. The mutation
that takes the entry out again is therefore struck down not by the evaluating but by
the protection against spoofing.

Fifty-two tests, ten mutations, all struck down. Full run: 1091 passed, 7 skipped.

With that section 8.8 is finished (D84–D86) and of XEP-0060 there remains: the
deleting and emptying of nodes, `<retract/>` as well as the access models `authorize`
and `roster` — for which a procedure of approval and roster groups as a rule of access
would be needed.

---

### D87. The node and its content ✅ — deleting and emptying

Two instructions one easily holds to be gradations of the same, and which concern
different things: **deleted is the node, emptied only its content.** Whoever has
emptied goes on publishing to the same recipients; whoever has deleted, to nobody.

The test server could do neither of the two up to here — `/pubsub delete` had always
existed in the console, and the server answered it the way it answers everything
unknown. The missing part was therefore not the client but the far side.

**A deleted node takes four things with it**, and the fourth is the reason for
writing it down: items, settings, subscriptions **and roles**. Would the roles stay
standing, the next node of the same name would inherit a list of exclusions nobody
sees any more — and the owner would wonder why an acquaintance cannot get at their
new node.

## The surviving mutation was none at all

At the emptying there stood at first `items.Clear()` instead of
`_pepNodes.Remove(node)`, and with a reason that sounded good: a node that arose
merely through the publishing would stand alone in the store — is it removed, then
the emptying would have deleted it. The mutation that does exactly that has
**survived**, twice, even after the test closed the gap through which it had fallen
the first time.

The reason: **the case does not exist.** `PublishPepItem` creates the setting before
it writes the first item, exactly like `CreatePepNode` — there is no node that stands
only in the store. The defence was directed against a state nothing can produce, and
was therefore not to be refuted.

Behind it lay the actual find: **the question "does this node exist" had two answers**
— a setting present *or* items present. The second was unreachable and would have
become a trap at the emptying. Now a node hangs on its setting, at one place and only
there; the same simplification cleared a second enumeration in `PepAffiliationsOf`
away with it. That is the find from D81 in a new shape: not a missing test, but **two
ways to the same decision.**

The test the first mutation uncovered stays standing all the same — it looked only
after the next publication, and that creates the node again. **A deleted one would
have looked afterwards like an emptied one.**

**One report per subscriber, not per subscription** — and without an id. That is the
counter-decision to D85, for the same reason: there single subscriptions ended, and
the id said which one. Here the node ends; to name an id would mean the others still
exist. For the same reason no second report under section 8.8.4 follows afterwards.

Two refusals that could have turned out differently:

- **A node without a store cannot be emptied** (section 8.5.3.2). For the opposite
  one could argue — the report is directed at the subscriber after all, and that one
  has possibly kept something. The XEP decides otherwise, and with the better reason:
  a `result` would be the information that something had been emptied, and the report
  the request to throw away something this node never delivered.
- **A `get` on `<delete/>` is a `<bad-request/>`** and no deleting. Without this
  check it would fall through as far as the configuring and would get the
  configuration of the node back — an answer to a question nobody has put.

Not implemented: the `<redirect/>` from section 8.4.2, with which a deleted node
points at its successor. It would be a reference the client would have to follow, and
without the second node a promise without backing.

A hundred tests, twelve mutations, all struck down. Full run: 1102 passed, 7 skipped.

---

### D88. What only the one deleting does not learn ✅ — the client side

The client side of D87, and it consists almost entirely of what is to be done
**after** the answer.

**A deleted node takes the subscription to it along, an emptied one does not.** That
is the same difference as in the server, only seen from the other side: after a
`<purge/>` the next publication comes to the same address, and whoever cleared up here
as well would afterwards have no entry any more about a subscription that still
exists — and would have to hold its reports to be forgeries.

**The one deleting gets no report.** The service sends the `<delete/>` to everybody
except the one who deleted — right so, but it means that exactly that one has to strike
their entry themselves. Whoever relied on the report would as the only one keep a
bookkeeping about a node they removed themselves. A refused deletion on the other hand
clears nothing up; that too is worth a mutation of its own.

**Struck is per service and not per name.** `urn:xmpp:omemo:2:bundles` is called that
at every account — whoever at the deleting takes merely the name of the node out of
the bookkeeping ends at the same time the subscription to the node of the same name of
somebody else and notices it only when their reports stay out. The test for it holds
two subscriptions to the same name at two accounts.

Incidentally: `PubSubBuilder.DeleteNode` wrote its namespace out as a string while all
other owner requests use the constant. Two spellings of the same thing hold until one
of the two becomes wrong.

Fifty-seven tests, seven mutations, all struck down. Full run: 1107 passed, 7 skipped.

With that of XEP-0060 there still remains `<retract/>` as well as the access models
`authorize` and `roster`.

---

### D89. A delivery and no report about the node ✅ — `<retract/>`

The opposite of D87 in one sentence: **deleting and emptying concern the node, a
retraction concerns an item.** On that everything further hangs. It therefore does not
go out once per subscriber, but **per subscription, with an id, and to a silenced one
not at all** — exactly like a publication, for it is a delivery.

That could be proved instead of claimed: the delivery of a publication and of a
retraction now runs through the same place, which only gets the content of `<items/>`
handed to it. For the silenced subscription there was afterwards nothing more to
consider — the test for it checks that it stays that way as well.

**Whoever may write may also retract.** The same check of the role as at the
publishing, and with that a `publisher` gets at foreign items in the same node as well.
The finer rule — everybody only their own — would be the better one, but would
presuppose remembering who wrote which item. That store does not exist here, and
without it the rule would be merely claimed.

Two refusals, both for the same reason as in D87: an item that does not exist gets
`<item-not-found/>`; a node without a store `<unsupported
feature='persistent-items'/>`. A `result` would in each case be the information that
something had been retracted — and the report to the subscribers the request to throw
away something they never got.

One test was wrong at first, and the answer of the server was the better one: for a
**foreign** node it expected `<forbidden/>` with the reason from D81 — at a node that
does not exist nobody has a role. For the owner that does not hold: **they are
recognised and not looked up**, because a PEP node belongs to the account. They
therefore lack not the permission but the item, and exactly that `<item-not-found/>`
says.

The last retracted item leaves the node standing. A node that disappeared with its
content would be gone without an announcement for its subscribers — and the next
publication would create a new one nobody has subscribed to.

**What the drawing together uncovered along the way:** the mutation that sends a
publication out without its `<item/>` envelope has survived. This suite checked the
content of a delivery, the origin and the id of the subscription — **never however the
id of the delivered item.** That is no formality: a client that keeps items by their
id passes over an item without one entirely. The content would arrive and would be
lost all the same.

A hundred and seven tests, nine mutations, all struck down. Full run: 1114 passed, 7
skipped.

---

### D90. The part that was there already ✅ — `<retract/>` on the client side

The shortest stage of this series, and for a reason that belongs to it: **the client
could read incoming retractions from the beginning.** `PubSubEvent` knows `Retract`
together with the list of ids concerned, since `PubSubManager.ProcessEvent` exists —
only none ever arrived, because no server in reach sent one. Only D89 delivered the
far side, and since then the branch has run for the first time. The same story as at
the deleting in D88, only without the clearing-up part.

For there is nothing to clear up here, and that is the only decision of this stage: **a
retraction concerns an item and not the node.** The subscription stays standing —
unlike at the deleting, where it goes along. To strike it here as well would be a loss
without an occasion: the node still exists, and the next publication would come to an
address this client no longer knows. The test for it publishes once more after the
retraction and checks that it arrives under the same id.

What arrives is solely the id of the item — a retraction has no payload. Whoever does
not read it knows that something has changed, but not what, and has to fetch the whole
node anew.

Sixty tests, six mutations, all struck down. Full run: 1117 passed, 7 skipped.

With that XEP-0060 is finished except for the access models `authorize` and `roster` —
for which a procedure of approval and roster groups as a rule of access would be
needed.

---

### D91. The group that never made it to the server ✅ — roster groups

On the way to the access model `roster` it turned out that the precondition is
missing: **the test server knew no roster groups.** And not only that — it acted as
though it knew them:

- `RosterStanzaBuilder.SetItem` sends `<group/>` along, since it has existed.
- `RosterItem.Groups` keeps them at the client, `/roster` shows sorted by them.
- The comment in the roster handling of the server has always said that a set changes
  "name **and groups**".
- Read the `<item/>` was only as far as its attributes.

The group arrived, was discarded silently, and the push brought the same entry back
without it. **Because a push replaces the groups of an entry, it thereby disappeared
at the client as well** — what the human had set was gone the blink of an eye later,
and nothing looked like an error.

**Two places at which the same would have happened once more** came out at the drawing
along:

- The **handshake** (`UpdateRosterEntry`) built the entry anew field by field. The
  freshly set group fell out in doing so, because `AddContactAsync` sends a presence
  request straight after the set — the test was red although the reading had long been
  right. Now the existing entry is changed with `with`; that knows the fields that are
  still to come as well.
- The **store** (`FileAccountStore`) wrote the roster field by field likewise. Without
  the addition the groups would not have survived any restart of the server.

**The version of the roster counts them along** (RFC 6121, section 2.6). That is the
part at which nothing else would come out: would the version stay the same after a
regrouping, a client that has cached it would get an empty result at the next logging
in — and would keep the old division for ever. The error would show itself only days
later and at a different device.

To that an `XmlEscaping.Unescape` for the places that read a stanza with a pattern
instead of taking it apart. **The ampersand last:** whoever replaces it first makes a
`<` out of `&amp;lt;` — out of a text that is about a character becomes the character.
The test for it carries a group named `A&lt;B`, which means exactly that literally.

Six tests, six mutations, all struck down. Full run: 1123 passed, 7 skipped.

---

### D92. The list the owner keeps anyway ✅ — access model `roster`

The fourth of five models, and after D91 almost a formality: whoever stands in the
roster of the owner gets in; are groups named, only whoever stands in one of them.

**One entry suffices, a state of presence is not demanded** — that is the difference to
`presence`, and it is no inexactness but a different question: there it is about who
*may see me*, here about whom *I keep*. The two can go apart, and then they are two
answers and not one approximate one.

**Without named groups the whole roster gets in.** To read the empty list as "nobody"
would be the other possibility and the poorer one: it would make `roster` in its basic
setting equal in effect to an empty `whitelist` — two names for the same thing, and one
of them would mislead.

The list of groups stands in the form even when another model holds. It is a setting of
the **node** and not of the model: whoever changes from `open` to `roster` is to be
able to set the list beforehand, instead of leaving the node standing open for the
whole roster between two instructions.

`pubsub#roster_groups_allowed` is the first field of this house that carries **several
values**. The helper for forms said expressly up to here that multiple values were not
needed — now they exist, and a `list-multi` of which only the first value were read
would be exactly the silent shortening this house otherwise writes against.

Incidentally a find of the same kind as in D91: **the console command `/pubsub access`
did not know `whitelist`** — it has always taken only `open` and `presence`, while the
help text beside it and the README promised all three since D82. It now reads the names
out of the same place as the form.

Five tests, seven mutations, all struck down. Full run: 1128 passed, 7 skipped.

---

### D93. The model at which asking and being allowed are two things ✅ — `authorize`

The fifth and last access model. **At all the others the same rule decides two
things:** whoever may not get in may not subscribe either. Here not — everybody may
ask, for the asking is the procedure. Whoever threw both together would make the
procedure of approval unreachable: to be allowed one would already have to be allowed.

With that `PubSubSubscriptionState.Pending` gets a sense for the first time. The state
has stood in the code since D71, with the reason that a `pending` looks like a promise
and is none — **on paper**, for no node could create one. Now one can, and at three
places in the server there stood `subscription='subscribed'` as a fixed string. Each of
them was from that moment on a claim.

The promise goes through the door D84 built: the list of subscribers. There it stood
expressly that the state is entered fixedly and that this would be "one of the places
that need a real state" as soon as `authorize` exists — and likewise that a
`subscribed` is "no instruction but a confirmation". Both now hold the other way round,
and the reason was noted back then already: *without a procedure of approval there
would be nothing that had been a question beforehand.* Now there is something. **A
`subscribed` on an applied-for subscription is the promise, on a promised one it stays
the confirmation from before** — and that does not report itself, because nothing has
changed.

## What `authorize` uncovered along the way

**The incidental delivery did not ask the access model.** Presence contacts got every
publication — from a node too whose model barred them from the fetching. The model held
the door shut and let the report through, in which the item stands complete. For
`whitelist` and `roster` that was wrong since D82 and D92 and nobody noticed, because
both models were checked only at the fetching and at the subscribing. At `authorize`
the approval would thereby have been a mere formality: whoever waits would long since
have got everything.

Now this way asks the same place too — one line, and it clears three models up at once.

And a test has lost its example **for the second time**, both times for the best
reason: "an access model nobody offers is refused" was called `whitelist` until K13 and
`authorize` until D93. Both are now offered, because they can be enforced. What remains
is the case there will always be: a name nobody has given out.

A hundred and seventeen tests, ten mutations, all struck down. Full run: 1133 passed, 7
skipped.

**What is still missing:** the request for approval under section 8.6.1 — the message
with the form over which a foreign client shows the application and answers it. As long
as it does not exist, the owner learns of the application only when they look. That is
the next stage, and it does not hang in the air: without it nothing would be wrong even
today, only inconvenient.

---

### D94. Two doors, one room ✅ — the request for approval

The application is now put before the owner instead of waiting for them (section
8.6.1) — and the answer to it arrives (8.6.2).

**Two doors to the same decision, and therefore no second decision.** Approve an
application could be done over the list of subscribers since D93; now it goes over the
form as well, and both ways call the same place in the account. Two doors are necessary
all the same: **the list is the view of an administrator, the form the one of a human
whose client shows them a question.** Whoever had only the list would demand of every
client that it can administer subscribers.

From that follows the coupling that makes this stage one at all: **a form nobody can
answer would be worse than none.** It does not suffice to put the question — whoever
puts it has to accept the answer, otherwise a human approves something and nothing
happens. This is why the reading and the writing of the form stand beside each other in
one file.

Three decisions in the small:

- **`pubsub#allow` stands at "no".** A form that already stands at yes makes a promise
  out of the clicking away.
- **A "no" to a question from earlier ends no promised subscription.** Otherwise the
  order of two messages would decide what holds — a form arriving late would take from
  somebody something they have long had.
- **What is not understood here is not swallowed.** A form about a foreign node or one
  that cannot be read goes its ordinary way on as a message. To let a message disappear
  without a trace is the dearest way of being polite.

  The test for it did not check that at first, and the mutation that removes the check
  of the node has survived: it sent the foreign form to the account of the sender, where
  it could have no effect anyway. **Both versions did the same thing — namely nothing.**
  Now it goes to a third party, and the difference is to be seen: without the check it
  never arrives at them.

The request itself is a `headline` and is not kept. **It is a convenience and no
carrier of the state:** the application stands in the subscription, the message says
only that it exists. Whoever was offline misses the message and not the application —
and a kept one would be the poorer information, because it would describe a state of
back then that can long since have been decided.

A hundred and twenty-two tests, seven mutations, all struck down. Full run: 1138
passed, 7 skipped.

With that XEP-0060 is finished in the extent this project needs: all five access
models, roles, subscriptions together with ids and settings, administration of nodes,
retraction and approval.

---

### D95. Two questions, one property ✅ — `authorize` on the client side

The client side of D93/D94, and its core is one line that had looked right since
D71: **a `pending` was discarded.** The caller got `null` — the same answer as to a
refusal.

That was the right answer to "am I subscribed" and the wrong one to **"what have I
applied for"**. Two questions hung on one property. And the second is not
incidental: **the id of the application comes from the service.** Without it the
client cannot assign the promise that arrives later as a report to any question of
its own — between them lies a human who answers it, and this is why it does not come
as an answer to the IQ.

Entered the `pending` therefore now is, but as what it is: `IsSubscribed` counts what
was promised and not what was entered. The confusion D71 warned about stays ruled out
— only at a different place.

**The rule from D86 still holds, and it becomes more exact.** There it read: a
promise comes on a request, whoever accepts it unasked can be signed up by a service.
Right — only there is now a case in which it was demanded, and this client recognises
that by its **open application**: promises without such a one are still refused.

On the other side the client puts the application before the owner and answers it —
**shown and not answered**: whoever promises is a human. A client that answered of its
own accord would decide about foreign access after a rule nobody has seen.

One mutation survived and pointed at the test again: "promised is also what is
promised already" got through because the unrequested promise in the test carried a
**foreign id** — refused it was by that and not by the rule. The test now sends both:
the invented id and the right one. **Promised is promised** — a second promise is no
change and does not report itself.

Sixty-three tests, seven mutations, all struck down. Full run: 1141 passed, 7
skipped.

---

### D96. Three lists of the same commands ✅ — the console in the README

Drawn along, and compared in both directions at that: **no command in the code the
README does not name; none in the README that does not exist.** The PubSub
subcommands, the top-level commands and `/omemo` are counted through once each.

They exist namely **three times**: in `PrintHelp`, in the help of `/pubsub` and in the
README. Three lists of the same thing hold until one of them becomes wrong — and
exactly that had happened:

- **`/fix` was missing from the README entirely.** The command has existed since D60,
  the table of features names it ("in the console `/fix <text>`"), the help of the
  console too — only the list of commands did not, that is, precisely the place
  somebody looks who wants to know what they can type.
- **`/pubsub access` promised three models, `create` knew two.** The first was fixed
  since D92; at the second the same shortening still stood in the text.
  <b>Whoever wrote `whitelist` got an open node and a message of success</b> — the
  quietest way of losing a setting. Now `create` too reads the names out of the place
  the form reads them from.
- Three aliases (`rostergroups`, `authorize`, `fp`) were noted nowhere.

And the short help now says that it is one: the five PubSub lines in `/help` looked
like the whole set; they are five out of twenty.

**Why that could run apart at all:** the console has no tests. It is the only corner
of this project in which a claim without backing comes out to nobody — no mutant can
strike anything down here, because nothing is looking. The comparison therefore ran as
a throwaway script over both files; to build it in as a test would mean writing the
path of two text files into the test suite, and the move to `HermodTests` is still
outstanding.

Full run: 1141 passed, 7 skipped.

### D97. The protocol moves out ✅ — Ratatoskr

The move itself came from outside: client, server, XEPs and the test suite now lie in
**Ratatoskr**, a repository of its own under `libs/`, with the namespace
`org.GraphDefined.Vanaheimr.Ratatoskr`. Here stay the console, its tests and the two
foreign far sides in `tools/`.

This entry is about what such a move drags along behind it. **Four things were broken
afterwards, and three of them would not have reported themselves.**

**The compiler reported two lines, meant were four.** `IPPort`, `IPv4Address` and
`IPSocket` come from Hermod, and nobody had ever written a `using` for it — the
namespace lay *beneath* Hermod, the types came in over the nesting. Two files in the
library, two in the federation tests. That is the friendly sort of error: it stands in
the build log.

**With the same nesting a reason has expired.** At the alias
`using IPAddress = System.Net.IPAddress;` it stood that it has to stand in the body of
the namespace declaration, because a namespace member wins against an alias of the
compilation unit. That held as long as the namespace lay under Hermod. Now Hermod's
`IPAddress` comes only over a `using` directive, and against that the alias wins — it
therefore stands at the top with the others again. The comment now says both: why the
alias is needed, and why it no longer has to be in the body.

**Three tests have skipped themselves silently since then.** The OMEMO oracle was
looked for by walking up from the output until `WORKPLAN.md` lay there — and from
there under `Jabber.Tests/XMPP/XEPs/Orakel/`. Both marks belong to the program and not
to the library, and both were wrong after the move. The message for it read **"The
oracle is not reachable (python-omemo in WSL …)"** — it sounds like a missing
reference implementation and not like a wrong path. That is exactly the difference
between **7 and 10 skipped**, that is, between "the far side stood ready" and "the far
side was never asked".

Looked for is now the script itself, and **if it is missing the run is red and not
skipped**: the oracle lies in the same project as the tests, so a missing one is a
broken checkout. Skipped is only what really is down to the environment.

**Three generator scripts wrote into the void.** `tools/unicode/` and
`tools/stringprep/` fetch the Unicode file and RFC 3454 respectively and write
`Common/BidiClasses.cs`, `Common/ContextTables.cs` and `Auth/StringPrepTables.cs` out
of them. Their target stood as `parents[2] / "Jabber" / …` in the source. At the next
change of Unicode they would have laid a fresh `Jabber/Common/BidiClasses.cs` beside
the console, reported "done", and the table that is actually compiled would have
stayed the old one. They have moved to `libs/Ratatoskr/tools/` with what they produce.

**And two dependencies stood in the wrong place — both worked all the same.**
BouncyCastle stood in `Jabber.csproj`, where since the move no OMEMO lies any more; in
`Ratatoskr.csproj` stood neither it nor `Microsoft.Extensions.Logging`. It compiled
nevertheless, because Hermod brings both along. Exactly against that the comment
warned that stood above the package: *whoever uses a transitive dependency directly
loses it at the moment at which the previous owner puts it down.* The comment has
wandered along, the package too; the same reason now stands at the express
`ProjectReference` of the federation tests on Hermod.

**A stopgap has settled itself.** In `Jabber.csproj` there stood two
`InternalsVisibleTo` names — the second "for the case that the tests wander to
`HermodTests` later". They have wandered, only somewhere else. Now there stands one,
in `Ratatoskr.csproj`, and it names the assembly that exists.

**The README is divided, not moved.** The big one stays here: it describes both
together, because both arose together and the decisions behind them stand in this work
plan. Ratatoskr gets the extract out of it for whoever uses the library without this
console — XEPs, RFC conformance, server, test vectors, OMEMO. **What holds for the
checks against foreign far sides stays here**, for here lie the setups. Drawn along
are moreover the paths in both `setup.sh` that still pointed at `Jabber.Tests`.

**No mutations for this step.** There is no new production code — except for the one
line that decides where the oracle is looked for, and that is shown by three tests
running again instead of skipping themselves.

Full run: 1133 passed, 7 skipped; to that 8 for the console.

---

### D98. The tests follow their setups ✅ — interoperability moves to Jabber

D97 wrote down the rule and did not carry it through: *"What holds for the
checks against foreign far sides stays here, for here lie the setups."* The
setups did stay — `tools/prosody/setup.sh` and `tools/ejabberd/setup.sh` are in
this repository. The tests that need them stayed in Ratatoskr, which therefore
checked against far sides it cannot produce itself.

**The CI runner made it visible.** Written for Ratatoskr in E18a, it needed
fifteen lines of comment to explain what can never run on a hosted runner, and
its most informative result was "28 skipped". A gate that cannot reach a
quarter of its own statement is a weaker gate — and the comment explaining why
was the smell, not the fix.

Moved are seven files and the oracle: the federation and stream-management
tests against Prosody and ejabberd, and the three OMEMO tests against
python-omemo together with the script that fetches it. The namespace did not
have to change — `Jabber.Tests` already carries `…Ratatoskr.Tests` as its root
namespace, a decision from D97 that turns out to have been the right shape for
this.

**The move is exactly conservative, and that was checked rather than hoped:**

| | before | after |
|---|---|---|
| RatatoskrTests | 1133 passed, 7 skipped | 1110 passed, 1 skipped |
| Jabber.Tests | 8 passed, 0 skipped | 31 passed, 6 skipped |
| together | 1141 / 7 | 1141 / 7 |

Not one test was lost or gained; 29 changed sides. The one that still skips in
Ratatoskr checks a property which exists only in STARTTLS operation, and the
six in Jabber.Tests are the ones that need the **incoming** way, which the
Hyper-V firewall discards from WSL to the Windows host.

**The one real cost is a second `InternalsVisibleTo`, and it is not the stopgap
D97 removed.** That one named an assembly for a move that had not happened.
This one names the suite that exists, and it is needed for exactly one member:
`XMPPServer.OnInstanceCreated`, the internal event the guard from D54 hangs
itself on. Without it the moved tests would run unguarded, and a programming
error in the server would land in Hermod's log again instead of failing the
test — the state D18, D19 and D54 took three steps to leave.

**The second cost is duplication, and it is named rather than hidden.**
`InternalErrorGuard` and `GlobalErrorWatch` now exist once per test assembly,
367 lines in two copies. The alternative was a `ProjectReference` from
`Jabber.Tests` back to `RatatoskrTests`, which would have restored exactly the
coupling this step removes. Two copies of test scaffolding can drift; a
dependency that undoes the point of the change is worse.

Ratatoskr's runner is now what Styx's is: build, test, done. It still needs
three checkouts side by side, because the relative paths to Hermod and Styx are
not a matter of tests.

Full run after the move: 1110 passed, 1 skipped in Ratatoskr; 31 passed, 6
skipped in the console suite.

---

### D99. The name says what the thing is ✅ — Jabber becomes XMPPConformanceTests

"Jabber" said where this came from, not what it does. Since D97 the protocol
lives in Ratatoskr, and since D98 every check against a foreign implementation
lives here. What is left is a suite of conformance and interoperability checks.

| before | after |
|---|---|
| `Jabber.Tests/` | `XMPPConformanceTests/` |
| `Jabber.slnx` | `XMPPConformanceTests.slnx` |
| `…Ratatoskr.Jabber.Tests` (AssemblyName) | `…Ratatoskr.XMPPConformanceTests` |
| `Jabber/` (the console) | its own repository, [XMPPConsole](https://github.com/Vanaheimr/XMPPConsole) |

**The console left in the middle of this step, and that was the better cut.**
It had been renamed to `XMPPConsole/` here first; then it turned out that it
already had a repository of its own, and the eight tests of `ConsoleOutput`
went with it. They belong there: they check that the input line survives an
output, which is a question about a program and not about a protocol. What
stays behind is a suite that has exactly one reason to exist — and no longer
"two things that have nothing to do with each other", as the README had to
admit since E19.

**One of these names lives outside this repository.** The `InternalsVisibleTo`
in `Ratatoskr.csproj` has to spell the assembly name exactly; it is what gives
the moved tests `XMPPServer.OnInstanceCreated` and thereby the guard from D54.
That is the harmless direction, though: a name that no longer fits does not
switch the guard off quietly, it fails the build with `CS0122`. Which is why
the rename and the pointer to it are **one** commit — split apart, they would
leave a state in between in which nothing builds.

**The history above keeps its old names.** `Jabber/Server/S2SStream.cs`,
`Jabber/Common/BidiClasses.cs`, `Jabber.csproj` — those name what stood there
at the time, and several of them had already ceased to exist with D97. What did
follow are the links and the live instructions: a link that does not resolve is
a defect, and E16n was about exactly that. Renamed as well are the two test CAs
in `tools/*/setup.sh`; certificates already generated keep their old subject,
and nothing matches on it.

**Not renamed are `JABBER_PROSODY_CERTS` and `JABBER_EJABBERD_CERTS`.** They
live in the environment of whoever runs the tests, not in this repository, and
renaming them would skip every interoperability check until each machine had
been changed over. The count of skipped tests would report it — but a rename
that needs the health check to be noticed is one to make deliberately and not
in passing.

**Nothing was lost in the move, and that was counted rather than hoped:**

| | before | after |
|---|---|---|
| RatatoskrTests | 1110 passed, 1 skipped | 1110 passed, 1 skipped |
| this suite | 31 passed, 6 skipped | 23 passed, 6 skipped |
| XMPPConsole.Tests | — | 8 passed, 0 skipped |
| together | 1141 / 7 | 1141 / 7 |

The old root `README.md` was a note to self: a list of XEPs with a mark for
what was done. What it still held that the work plan did not stands under
"Optional" now; its place is taken by the document that describes this suite.

What still says `Jabber` is the directory on this machine and the three remote
URLs. Those are not in the repository's hand.

---

### D100. A gate that could not exist ✅ — and what it is honest to call it

This repository had no CI, and the reason was one line: the three `.gitmodules`
URLs read `ssh://git@git.graphdefined.com:5001/`. That host is not routable from
a hosted runner, and an SSH URL would want a deploy key per repository before
the first clone. Nothing else could be tried until that changed. They are the
public GitHub mirrors now, the same ones the DNS, NTS and SSH conformance suites
name, which is what lets `submodules: true` work with no secret at all.

**What the gate is, said plainly.** Every check here needs a far side a hosted
runner does not have, so `ci.yml` runs `TestCategory!=WSL`: two tests. Calling
that a conformance gate would be a lie. What it really guards is the compile,
and that is not nothing — the `InternalsVisibleTo` that gives these tests the
server's internals is written inside Ratatoskr and names *this* assembly, so the
two repositories can only be moved together. D99 named that risk; nothing but a
compile catches it, and a compile does.

**The Linux leg is no longer a question.** Ratatoskr's own CI has said since
E18a that a second matrix entry was "worth it — but not before someone has seen
it pass". It has now been seen: this suite builds on Debian 13, .NET 10.0.302,
0 errors, and the Debian leg finishes faster than the Windows one.

**`submodules: true`, not `recursive`.** XMPPConsole came in as a fourth
submodule and brought its own Hermod, Styx and Ratatoskr — pinned at revisions
that are not these. Recursing put two revisions of the library under test in one
tree, with some 130 MB of duplicates beside them. The console has since gone
back to pinned submodules of its own, so the reason stands even though the
sibling-layout detour did not.

| | measured |
|---|-----|
| gate, windows-latest | 2 passed, 0 skipped |
| gate, debian-13-container | 2 passed, 0 skipped |

---

### D101. Two lanes that owe no skips ✅ — the prerequisite gets a name

Unfiltered, this suite is green at "2 passed, 27 skipped" on a bare runner and
green at "29 passed" in the container. **The same colour for the run that
measured everything and the run that measured nothing** — and which it was has
to be read off a second number by hand, every time. D54 and D97 were both
exactly that failure, twice caught by luck.

`TestCategories` follows the DNS and NTS suites, down to the name of the
category CI filters on: `WSL`. It is not the truest word — the far side is WSL
on the developer machine and a `debian:13` container in CI — but one filter that
reads the same in every sibling repository is worth more than a better name. The
two strings already in use keep their spelling exactly, lower-case `ejabberd`
included, so a saved filter keeps working.

Now each lane owes **zero skips**: the gate 2/0, the interop lane 27/0. Any skip
anywhere is a finding.

**The placement is not uniform, and that is the whole of it.** Seven of the eight
tests in `AForeignPeerStreamManagementTests` need the far side;
`ThePatienceCoversWhatTheClientMayTake` does not. A category on the fixture
covers that one too — NUnit has no way to take one off again — and
`TestCategory!=WSL` would then select nothing at all. **A gate that runs zero
tests passes.** So it sits per method there, and on the class where every test
qualifies.

The filter this replaced was `FullyQualifiedName!~OmemoOracleTests`: a name that
says which type to leave out and never why.

---

### D102. A trigger that matched nothing ✅ — and a cancel that erased the attribution

Two faults in the workflows of the neighbouring repositories, and both were
invisible in the same way: the thing that would have reported them read as if
there were nothing to report.

**Ratatoskr's CI never fired.** It said `on: push: branches: [main]`, and after
the rename to `master` no such branch existed on any of its three remotes. A
trigger that matches no branch name produces no error — the Actions tab simply
stays empty, and the badge added in E18b reads *"no status"*, which looks like
"has not run yet" rather than "cannot run". The history proves the sequence:
successful runs on `main` on 4 and 11 August, then silence. Hermod and Styx both
said `master`; this was the outlier.

**The concurrency group cancelled the wrong runs.** `group: ci-${{ github.ref }}`
with `cancel-in-progress: true` is right for pull requests and wrong for pushes:
the first of two quick pushes has its run killed, gets no verdict, and nobody
comes back to fill the hole. The code is still tested — the second commit
contains the first — what is lost is **the attribution**. Once the surviving run
is red there is no way left to say which commit did it.

Measured before changing it, and the answer differed per repository:

| | push runs | cancelled | commits with no verdict |
|---|---|---|---|
| Ratatoskr | 4 | 0 | 0 |
| XMPPConsole | 5 | 1 | 1 — `be6e872` |

Ratatoskr had not yet paid, and only because it was firing on a branch that did
not exist. XMPPConsole had: `be6e872` was superseded ninety seconds in and
carries a grey cancellation mark, which reads as though something had gone wrong
with it. Nothing did. Nobody asked.

Keying the group on the SHA, and not merely turning `cancel-in-progress` off, is
what makes it hold for more than two pushes: a group keeps at most one run
*pending*, so a third push would discard the second before it ever started.

---

### D103. The far side that would not start ✅ — root, and a message that pointed elsewhere

Every nightly run failed at `Set up Prosody`, in both jobs, before a single test
had been reached. The cause was neither the setup nor the certificates:
**Prosody refuses to run as root.** On the developer machine the script runs as
an ordinary user; in the container everything is root. So it could only ever
appear here — and the workflow had been merged on the strength of a WSL run,
which is precisely the difference between an indication and a proof.

**The switch is placement-dependent, and that was measured rather than assumed.**
Prosody provides `run_as_root` for this case, and the first attempt appended it
to the end of the generated config. It parsed, it loaded, and **the daemon still
refused**: the check reads `config.get("*", "run_as_root")` — the *global*
section — and in Prosody's config language every setting after a `VirtualHost`
belongs to that host. This is the same trap the `s2s_secure_auth` comment in
that very file has described all along, and it caught the next reader of it.

| at uid 0 | result |
|---|---|
| no setting | "Danger, Will Robinson!", `prosody.log` empty |
| setting after `VirtualHost` | *unchanged* — parsed, loaded, no effect |
| setting in the global section | certificates loaded, WebSocket serving |

Reproduced with `unshare -r`, which grants uid 0 without any real privilege —
and uid 0 is exactly what Prosody's check reads.

**The second defect is the one that made this expensive to read.** The script
reported `ERROR - Prosody has loaded no certificates` and tailed `prosody.log`,
which was empty because Prosody had never got as far as writing it. **It named
the one thing that was not wrong** — the certificates had been generated and
verified with `openssl verify` twenty lines earlier. What said what actually
happened was `prosody.out`, and nothing looked there. The failure branch now
shows both, stdout first, and says what an empty log means. A start that never
happened has to be distinguishable from one that could not read its keys.

ejabberd does not share the problem, and that was checked rather than hoped: its
launcher only warns under root, and only because this setup already blanks
`INSTALLUSER` — with it set, `ejabberdctl` would try to `su` to a user the
container does not have.

**The first run in which this repository measured what it exists for:**

| | tests | passed | skipped |
|---|---|---|---|
| interop, pinned submodules | 29 | 29 | 0 |
| interop, submodules at master | 29 | 29 | 0 |

The referee and the pinned set say the same thing, so the pins are hiding
nothing at present. Prosody 13.0.1, ejabberd 24.12 and python-omemo, native in
the container and on the same loopback as the server under test — which is why
the four tests that skip on Windows as "only inside WSL" run here: they gate on
`OperatingSystem.IsLinux()`, and the Hyper-V firewall that discards WSL's
inbound connections has no counterpart in the container.

---

### D104. The oracle only Windows could ask ✅ — OMEMO becomes runnable in CI

*This landed before D100 to D103 and is written down after them; the number
follows the writing, not the work.*

Of the twenty-nine checks in this suite, twenty-six answer a missing far side
with `Assert.Ignore` and a reason. The three `OmemoOracleTests` answered it with
**failure**, and that made them the one fixture no runner could simply be
pointed at.

**The oracle was reached through Windows.** `Call` started
`wsl -d Debian -- bash -c "…"` and rewrote a Windows drive path to `/mnt/c/…` —
a host assumption baked into the *test*, not into the oracle, which is plain
Python and cares about neither. On Linux `Process.Start("wsl")` therefore threw
a `Win32Exception` inside the `[OneTimeSetUp]` probe, before
`_reasonForSkipping` could be set — and an exception out of `OneTimeSetUp` is
not a skip, NUnit fails every test in the fixture with it. Measured on Debian 13
before the fix: **14 passed, 3 failed, 12 skipped**, and the three failures said
*"the oracle is not to be found"* while the checkout was perfectly sound.

The call now splits on `OperatingSystem.IsLinux()`: `python3` directly, with the
arguments as a list, so the quoting that the detour through `bash -c` needed
falls away with the detour. `wsl.exe` stays for the Windows host alone, and
`WslPath` is a no-op on Linux — not only for the arguments, because the state
file of `TheReferenceCanReadWhatWeWrote` travels *inside* the job, where no
argument list can help. A failure to start is caught and handed to the probe as
an exit code: **nothing there to start — no `python3` on this Linux, no
`wsl.exe` on this Windows — is the environment speaking**, exactly like a
missing python-omemo, and skips.

**A second trigger for the same red, and this one fired on any platform.** The
oracle was located by walking upwards from `AppContext.BaseDirectory` until
`XEPs/Oracle/omemo_oracle.py` appeared. That walk finds nothing the moment the
output lies outside the repository — which is precisely what the invocation
**both setup scripts print** does: `--artifacts-path /tmp/conformance-artifacts`
keeps the Linux build out of the Windows tree. The project's own documented
command thereby made three of its own tests fail. `XMPPConformanceTests.csproj`
now copies `XEPs/Oracle/**` next to the assembly, so the lookup no longer
depends on where the artifacts go.

**D97's decision stays intact**, and it is the reason the fix is a split rather
than a blanket `Assert.Ignore`: a missing oracle is RED, because the oracle lies
in this project and a broken checkout is not a property of the environment. Only
a missing python-omemo skips.

| where | with python-omemo | without it | without python3 | script removed |
|---|---|---|---|---|
| WSL Debian 13, artifacts outside the repo | 3 passed | 3 skipped | 3 skipped | red |
| Windows host, through WSL | 3 passed | — | — | — |

**What it unlocked.** Until this landed the gate had to exclude the fixture by
name — `FullyQualifiedName!~OmemoOracleTests`, the filter D101 replaced with a
category — and the nightly could install python-omemo without being able to get
anything out of it. Since D103 the three run in the container like everything
else, and they are three of the 29 that pass there with nothing skipped.

---

### D105. Which platform is not the question ✅ — and the firewall was innocent

The four inbound federation tests decided whether to run by asking
`OperatingSystem.IsLinux()` and skipped with *"only inside WSL"*. The entry
under "Later" that asked for this said the stand-in agrees today by a
coincidence of two firewalls. **Measuring it showed the coincidence was not the
one written there** — and the correction is worth more than the switch.

`TestEnvironment.RequireInboundFromThePeer` now opens a listener on `0.0.0.0`,
drives a connection from the peer's side through bash's `/dev/tcp`, and reports
whether it arrived. The DNS and NTS suites carry the same class for the same
reason.

**It is not NTS's `RequireWslInboundTcp` with the names changed, and copying
that one would have been wrong.** It probes the Windows host *address*, because
its tools dial the host. Ours dial the domain `localhost` — the only name the
setups can hand our side without an `/etc/hosts` entry and thereby without root.
Different path, different question, and the wrong one would have returned "ok"
here and let four tests run into a failure that says nothing about the code.

**Two obstacles where the tests had always named one:**

| leg | result | what it means |
|---|---|---|
| `localhost` from WSL | refused in milliseconds | never leaves the VM — under default NAT networking that name is WSL's own loopback. No firewall involved |
| host address, listener in `python.exe` | connected | the host is reachable from WSL, and the subnet is not blocked |
| host address, listener in `testhost.exe` | nothing arrived | **two `Block` rules** for this repository's testhost.exe on the Public profile — where the WSL vEthernet interface lands |

Windows Firewall filters **per executable**, a dismissed prompt leaves a `Block`
rule behind, and Block beats any number of Allow rules beside it — there were
dozens for the same binary, and they changed nothing. That the two legs
disagreed only because one listener belonged to Python and the other to the test
host is the whole finding: a probe that had asked "is this host reachable" would
have answered yes and been useless.

So *"the Hyper-V firewall discards every connection from WSL to the host"*,
which these tests said about themselves since P4, was the wrong shape twice
over: it is not the subnet, it is the program — and for the path the peer
actually takes it is not the firewall at all. The comments are corrected rather
than removed, because what they got wrong is the instructive part.

The skip message names both possibilities and hands over the command that tells
them apart:

```
Get-NetFirewallApplicationFilter |
    Where-Object { $_.Program -match 'testhost\.exe$' } |
    Get-NetFirewallRule | Where-Object Action -eq Block
```

Verified on Linux with all three far sides up: **29 passed, 0 skipped** — the
four still run where they always ran. On Windows they skip as before, but with a
reason somebody can act on, and on a machine where the path *is* open they would
now run instead of being turned away by their own platform check.

**What this does not do.** The probe answers for TCP to a listener of ours; it
does not check that the peer resolves our domain to the right address, and
`localhost` is chosen precisely because resolution cannot be arranged without
root. Should the setups ever gain an `/etc/hosts` entry, that is a second
question and wants a second probe.

---

### D106. A pin nobody advances ✅ — Hermod +3, Styx +31

The pins do not follow their upstreams, and that is the point: a fresh clone
builds one known set, and D100 says so. What the arrangement does not provide is
an occasion to move them. Nothing in the gate notices when Hermod or Styx moves,
because a push over there does not touch this repository — so the gap grows
quietly, and **a pin nobody ever advances stops being reproducible and starts
being stale**. Styx had reached 31 commits.

What came in is not cosmetic, and it is worth naming because none of it is XMPP
while all of it lies underneath XMPP: Styx gained a self-contained CBOR library
(RFC 8949) with metrological values and COSE_Sign1 signing, and with it a run of
corrections that read like the entries in this plan — `Kilogram.FromG` shifted
by three decimal powers, metrology text parsing that read milliwatt as megawatt,
percentages that could be printed but not read back with `!=` inverted into the
bargain. Hermod ports `ExtractECPointFromCOSEKey` onto that reader.

**Measured before the commit, not after.** The order matters: a pin bump that is
pushed and then tested is a pin bump whose verdict arrives too late to change
it.

| what | result |
|---|---|
| solution, all nine projects | 0 errors |
| conformance suite, Windows | 5 passed, 24 skipped |
| gate filter, `TestCategory!=WSL` | 2 passed, 0 skipped |
| XMPPConsole | 8 passed, 0 skipped |
| **conformance suite, Debian 13** | **29 passed, 0 skipped** |
| **RatatoskrTests** | **1111 passed, 1 skipped** (6 m 21 s) |

The last two carry the statement. 29 of 29 means all three foreign far sides
answered — Prosody 13.0.1, ejabberd 24.12 and python-omemo — so the federation
still holds against implementations nobody here wrote, with 34 commits of new
ground underneath it. The single skip in RatatoskrTests is the documented one: a
property that exists only in STARTTLS operation.

Confirmed afterwards where it could not be arranged by hand: the gate green on
both platforms out of a **fresh clone** — no grown working directory, no 31
commits that arrived here one at a time — and the nightly green in the
container, 29 of 29 in both lanes.

**One consequence to know about, because it is easy to misread as a result.**
All four pins now equal their remote `master`, so `interop (submodules at
master)` checks out exactly what `interop (pinned submodules)` already has. Its
29 of 29 is a repetition, not a second opinion. The referee earns its keep again
at the next drift — which is the moment this entry is about, and the reason to
look at it before the gap is 31 commits wide.

Ratatoskr and XMPPConsole needed no move; both already stood at their remote
master.

---

### D107. Reading a file nobody here encrypted ✅ — XEP-0454 against pyca

OMEMO Media Sharing arrived from two sides at once: Ratatoskr `76c0a11` put
`AesGcmUrl` in the library — parsing the fragment and decrypting, no HTTP client
— and XMPPConsole `11eaf6f` grew `--chatlogs` and `--storeChatMedia` around it.
The cut between them is worth naming, because it is what makes this entry
possible: **the console decides whether to fetch, the library decides what the
bytes mean, and only the second is a protocol question.** So the checks belong
neither with the console nor with the transport but here.

Ratatoskr brought 260 lines of its own tests along, and they are not the problem
this solves. **They check `AesGcmUrl` against itself**, which settles the
arithmetic and settles nothing about the one thing at stake: the layout of the
fragment is contested between implementations, and a suite that encrypts and
decrypts with the same code agrees with itself whichever reading it picked. D62
to D65 found exactly that shape five times over — both sides computing the same
wrong thing and confirming each other.

The far side is `cryptography` (pyca), driven through
`XEPs/Oracle/aesgcm_oracle.py`. **It costs no new dependency**: the OMEMO oracle
already fetches that package because xeddsa needs it, so `fetch_oracle.py` and
the container setup are untouched.

| | what it pins |
|---|---|
| `WeReadWhatTheReferenceWrote` | fragment is IV then key, the stored file is ciphertext then the 16 byte tag, the plaintext survives — and `ToHttps` hands back a URL with no key in it |
| `TheOlderSixteenByteIvIsRefusedAndNotMisread` | a 16 byte IV is **refused**, not misread |
| `ATamperedFileDoesNotDecrypt` | one flipped bit in the ciphertext has to fail at the tag |
| `TheFragmentIsReadInEitherCase` | upper and lower case hex mean the same thing |

The second is why the fixture exists. XEP-0454 was read as a 16 byte IV for
years and older Conversations sent it that way; `AesGcmUrl` takes only 12,
because .NET's `AesGcm` accepts no other nonce length. **The point is not that
we refuse it — it is that we refuse it instead of misreading it.** A 16+32
fragment is 96 hex characters where 12+32 is 88, so a reader that simply took
the first 12 bytes would find a well-formed key and nonce, fail at the tag, and
blame the file.

**The mutation, because green proves nothing on its own.** Not the code this
time but the *oracle*: it was turned round to emit `key‖nonce`, which is what a
disagreeing implementation puts on the wire.

| test | under `key‖nonce` | why |
|---|---|---|
| `WeReadWhatTheReferenceWrote` | **red** | with its intended message, for key *and* nonce |
| `ATamperedFileDoesNotDecrypt` | **red** | at its own guard — the one insisting the untouched payload decrypts before tampering is claimed to show anything |
| `TheOlderSixteenByteIvIsRefused…` | green | rejects on length; order is nothing to it |
| `TheFragmentIsReadInEitherCase` | green | compares upper against lower of the same fragment |

Two of four catch a layout disagreement and two structurally cannot, which is
the right answer rather than a weak one — a test that went red at every mutation
would be measuring the oracle, not the reader.

**And the mutation found something about the harness before it found anything
about the code.** The first attempt changed nothing: four green tests against an
oracle that had been turned round. `XEPs/Oracle/**` is `Content` copied to the
output at *build* time, so `--no-build` left the old script standing next to the
assembly. The mutation had never arrived. Ten minutes of a test suite that
looked worthless and was merely unbuilt — the same class as D103's empty
`prosody.log`: nothing failed, the answer simply came from the past.

**What this deliberately does not do is test against Prosody and ejabberd.** An
`aesgcm://` link is text in a body to them — the ciphertext lies on an HTTP
upload service (XEP-0363, which Ratatoskr does not implement) and the decryption
never leaves the client. That a body arrives byte for byte is already shown by
the federation lane; measuring it again under this name would be a green run
claiming something it had not tested.

`ForeignSide` is the third caller `TestEnvironment` predicted in D105 when it
wrote the wsl/sh split a second time, so the mechanism moved there and
`TestEnvironment` delegates. `OmemoOracleTests` was expected to keep its own -
it carries a Windows path across the border inside a JSON job, where an
argument list cannot help it - and "for now" lasted exactly one commit:
db3ae67 sent it over the same border as the others. The path translation was
the argument *for* sharing rather than against it, since it is the same
wherever it is needed, and the `Category` alias D101 had to add went with it:
`System.ComponentModel` was only ever imported for the `Win32Exception` that
`ForeignSide` now catches.

Twenty-nine tests became thirty-three, and both gates say so:

| | measured |
|---|---|
| suite on Debian 13, every far side up | 33 passed, 0 skipped |
| gate filter, Windows and Debian 13 | 2 passed, 0 skipped |
| CI, both legs | green |
| nightly, pinned and against master | 33 passed, 0 skipped, twice |

The nightly is the one that answers the question the developer machine could
not: `cryptography` imports in the bare container, `fetch_oracle.py` picks the
right manylinux/cp313 wheels against Debian 13's Python 3.13.5, and the count is
33 rather than 29 — so the fixture ran instead of merely being compiled.

---

### D108. A binding nobody else offers ✅ — and a flag that cannot be claimed

**This is the first time this suite has caught a defect in a change it did not
make.** Everything before it checked work that was being done alongside; this
one arrived from Ratatoskr, was green in 1226 of its own tests, and is broken
against every foreign server.

`3cc2aa6 Bind the login to the certificate it arrived over` gave the client
channel binding, and `SaslMechanismPolicy` ranks the bound mechanism above the
stronger unbound hash — `SCRAM-SHA-1-PLUS` over `SCRAM-SHA-256`. The comment
there calls that ordering "the one point in this ranking worth arguing about"
and argues it well: channel binding is the only thing in the list that notices a
man in the middle holding a certificate some trusted CA issued him. The argument
is right. **The binding it reaches for is one the far sides do not have.**

Ratatoskr binds with `tls-server-end-point` (RFC 5929), a hash of the server
certificate. Prosody 13 over TLS 1.3 says, in its own log:

```
Channel binding 'tls-unique'   undefined in context of TLS 1.3
Channel binding 'tls-exporter' supported
Offering usable mechanisms: {SCRAM-SHA-1-PLUS, OAUTHBEARER, PLAIN, SCRAM-SHA-1}
Received[c2s_unauthed]: <auth … mechanism='SCRAM-SHA-1-PLUS'>
Sending [c2s_unauthed]: <failure …/>
```

So the client picks the bound mechanism, sends `p=tls-server-end-point,,` in the
GS2 header, and the server refuses it outright. `AuthenticationException: SCRAM
failed: not-authorized`. **There is no second attempt**: a SASL `<failure/>`
ends the exchange, so a mechanism chosen wrongly is not a slower login, it is no
login.

`TlsServerEndPoint.cs` names the alternative itself — *"Why this binding and not
`tls-exporter`"* — and declines RFC 9266 because it needs the TLS exporter API.
**That reason still holds.** This entry first claimed the opposite, that .NET 10
had `SslStream.ExportKeyingMaterial`; it does not. Checked by reflection over
.NET 10.0.11: `SslStream` has no member whose name contains *Export*, *Keying* or
*Material*, and neither `System.Net.Security` nor
`System.Security.Cryptography` carries an exporter under any name. The comment
in that file was right and the correction here is the whole reason to reread it:
`tls-exporter` is not something this client can implement by calling an API that
exists.

**What broke, and what did not:**

| | result |
|---|---|
| StreamManagement against Prosody and ejabberd | **14 failed** — 7 per peer, every one at the login |
| Federation against the same two | passed — S2S authenticates with SASL EXTERNAL and dialback, not with client SCRAM |
| OMEMO and XEP-0454 against their oracles | passed — no login involved |
| `ThePatienceCoversWhatTheClientMayTake` | passed — reads two numbers out of our own code |
| RatatoskrTests | **1223 passed, 3 skipped** |
| XMPPConsole | 29 passed |
| the gate, `TestCategory!=WSL` | 2 passed |

**The row that matters is the fifth.** Against `XMPPServer` both sides compute
`tls-server-end-point`, agree, and confirm each other — 1226 tests cannot see
this, and no amount of adding more of them would. It is the same shape as D62 to
D65, where five OMEMO defects survived because both sides computed the same
wrong thing, and as D107, where the fragment layout had to be checked against
somebody else's encryptor. **A self-test answers the question you asked it. A
foreign implementation answers the one you did not.**

Measured four ways, so that none of the cheap explanations survives:

- locally against the working tree — 14 red
- the nightly, pinned submodules — 14 red, same numbers, in the container with
  peers it installed itself. Not this machine, not these WSL peers
- the nightly, submodules at master — also red, so it is not a stale pin
- the gate and the neighbouring suites — green, so it is not the build

The three uncommitted files in `StreamManagement/` at the time are **not** the
cause and were checked rather than assumed: they move `Endpoint` from `String`
to `URL`, the connection is established, and the failure is at SASL afterwards.

**Fixed in Ratatoskr `caf476e`, and it took two goes at the second half.**

The selection was the easy part: a `-PLUS` mechanism is now a candidate only
when the server names *our* binding type in its XEP-0440 announcement. Having
the data was never the question — `tls-server-end-point` is derivable from any
server certificate, which is why that condition was true over every TLS
connection.

**The `y,,` flag took two attempts, and both were the wrong question.**

`y` says: *I support channel binding, and you appear not to.* The search was for
a condition under which the second half is true — and the first half is already
false. **A client that cannot perform any binding a server will accept does not
support channel binding**, whatever it is able to compute for itself. So `n,,`
is not a fallback from `y,,`, and `y,,` is not a weaker `p=`: it was never this
client's to send, and no condition on the announcement could have made it so.

The two attempts are worth keeping because they are how that was learned, and
because each is a fact about a real server:

| condition | Prosody 13 | ejabberd 24.12 |
|---|---|---|
| no `-PLUS` mechanism offered | fixed — it does offer `SCRAM-SHA-1-PLUS` | still `y`, still *"Invalid channel binding"* — it offers none |
| …and no XEP-0440 announcement | fixed | **unchanged** — its features over this connection carry `<mechanisms/>` and nothing else, and it refuses `y` regardless |

The second row is what ended the search: ejabberd announces nothing this client
could read as "I can bind", and refuses `y` all the same. Correctly — RFC 5802
section 6 obliges a server that supports channel binding to fail on `y`, and
from where it stands the claim is a lie or an announcement stripped in flight.
Guessing wrong costs the whole login, because a SASL `<failure/>` ends the
exchange.

Read forward, that also says when `y` becomes available again, and it is not
"when a better condition is found": **when this client can bind at all.** Then
the first half of the claim is true, the second is the ordinary case of a server
that offers no `-PLUS`, and the flag means what it says.

What that gives up is downgrade detection, and here it is worth nothing: this
client can perform no binding a real server accepts, so an attacker stripping
the `-PLUS` announcement removes something we were never going to use. That is
the uncomfortable reading, and it is better said than left to be noticed —
**against a server speaking TLS 1.3 this client has no channel binding it can
perform at all.** `tls-unique` is undefined there, `tls-exporter` is out of
reach, `tls-server-end-point` is taken by neither far side. The `-PLUS`
mechanisms were not a stronger choice that occasionally failed; they were a
choice that could not succeed, ranked first.

**33 of 33 afterwards, nothing skipped**, against Prosody 13, ejabberd 24.12 and
both oracles.

And one number did not move: RatatoskrTests stayed at 1223 passed, 3 skipped —
**not one test noticed the downgrade protection being switched off**, because
none of them can reach the case. The suite that found this could not have
checked the repair either; only the far sides did.

*Still open, and it is what would make the feature mean something:*
`tls-exporter` (RFC 9266) is what both far sides actually offer and what TLS 1.3
leaves available. It cannot be written against .NET as it stands — the runtime
exposes no TLS exporter — so it needs a TLS stack this client does not use, or
an API that does not exist yet.

---

### D109. A firewall that let go ✅ — and the leg that noticed

D105 built a probe with two legs and found two obstacles behind them. The first
is WSL's default NAT networking, where the peer's `localhost` is the peer's own
loopback and a connection to it never leaves the VM. The second was per-program
and was the surprise: two `Block` rules for this repository's `testhost.exe` on
the Public profile, left behind by a firewall prompt somebody once dismissed.

**One of the two is gone, and the probe said so before anybody looked.**

Today's run under Windows skips the six inbound tests as always, and the message
is no longer the one D105 recorded. Where it used to name both possibilities, it
now names one:

> The far side dials the domain 'localhost', and under WSL's default NAT
> networking that is WSL's own loopback — the connection never leaves the VM.
> **This host IS reachable from there (172.23.32.1 answered)**, so no firewall
> rule is what is missing: 'networkingMode=mirrored' in
> `%USERPROFILE%\.wslconfig` makes localhost shared between Windows and WSL, and
> only then does an inbound firewall rule become the next question.

Confirmed by hand, because a message is not a measurement:

```
Get-NetFirewallApplicationFilter |
    Where-Object { $_.Program -match 'testhost\.exe$' } |
    Get-NetFirewallRule | Where-Object Action -eq Block
```

**Zero rules, where D105 counted two.**

The part worth keeping is not that a firewall rule disappeared — that happens,
and nobody here recorded doing it. It is that **the diagnosis changed by
itself.** Nothing in the probe was touched between D105 and today. Its second
leg opens a listener *in the test host process* and drives a connection to the
host address from the peer's side — which is exactly the path the two Block
rules named — and when that leg started answering, the message it composes
changed with it. D105 said the pair is what makes the diagnosis actionable, and
this is the pair earning it: a probe that had only asked *did the peer reach us*
would still be answering "no", with the reason it gave three entries ago and no
way to notice that reason had expired.

**What this entry predicts, and does not measure.** With
`networkingMode=mirrored` in `%USERPROFILE%\.wslconfig` the peer's `localhost`
becomes this host's, and the six should run under Windows as well — leaving the
inbound firewall rule as the last question, and that one now has no Block rule
standing against it. Not tried here: mirrored networking changes WSL for the
whole machine rather than for this suite, and that is not a test's call to make.

The six are the same six either way. `RequireInboundFromThePeer` is reached from
five places in the source — one in the shared base, which runs once per far
side, and two each in `ProsodyFederationTests` and `EjabberdFederationTests` —
so six tests at run time. On Debian 13 all six run, as they always have.

**The measurement series this came out of.** All four pins stood at their remote
`master`, and this was measured before the bump rather than after:

| what | result |
|---|---|
| solution, all nine projects, Windows | 0 errors |
| **conformance suite, Debian 13** | **33 passed, 0 skipped** |
| conformance suite, Windows | 27 passed, 6 skipped |
| gate filter, `TestCategory!=WSL`, both platforms | 2 passed, 0 skipped |
| RatatoskrTests, Windows | 1223 passed, 3 skipped |
| HermodTests, Windows | 2141 passed, 0 skipped |
| StyxTests, Windows | 421 passed, 0 skipped |
| XMPPConsole.Tests, Windows | 29 passed, 0 skipped |

3850 tests under Windows — 3841 passed, 9 skipped, none failed — and 33 of 33 on
Debian 13. The pins followed in `dbde47d`, and `25ed22f` for the XMPPConsole
revision that landed seventeen seconds before the first of them was written.

**And one number that is two numbers.** RatatoskrTests reports 1223 passed and 3
skipped on Windows, 1225 passed and 1 skipped on Debian — the same 1226 total,
two different lines. The two extra Windows skips are
`TheAccountFile_IsReadableByItsOwnerOnly` and
`TheOmemoStoreFile_IsReadableByItsOwnerOnly`, which read Unix file modes; the
build points at the same place through two `CA1416` warnings. It is worth
writing down because D108 records "1223 passed, 3 skipped" as *the* figure.
Measured before and after on one platform, so what it says is true — it simply
does not say which machine, and a count that only holds on one of two legs is a
check waiting to be misread. Ratatoskr's own `ci.yml` carries the same split
and the same staleness: it expected 1204 where the suite owed 1226, corrected
with both its workflows in `d8ce7a8`.

*(This paragraph first said that file expected "1119 passed, 1 skipped". That
was wrong, and wrong in the direction that flatters the entry: the file had
carried per-leg lines for some time, and only the totals were behind. The figure
came from memory rather than from the file — in a paragraph whose whole subject
is numbers nobody re-reads.)*

---

### D110. A pin that stays behind ✅ — and a certificate that asked the wrong question

A month of drift, five submodules brought forward, one new one added, and two
defects that turn out to have the same shape: something asks the question that
is easy to ask instead of the one that decides.

#### The certificate

Both far-side setups minted their test chain with `-days 30` and guarded the
block with

```sh
if [ ! -f ca.crt ]; then
```

On day 31 the file is still a file, the block is skipped, and the peer comes up
on an expired chain — and goes on doing so at every run afterwards, because
nothing in that condition can ever become true again.

Nothing says so at the time, which is what makes it expensive. Prosody loads an
expired certificate without complaint and writes *"Certificates loaded"*; the
setup prints its endpoints and reports success. What speaks up is the next
suite, somewhere else entirely:

| | conformance suite, Windows |
|---|---|
| before | **9 failed**, 9 passed, 15 skipped |
| after | **0 failed**, 18 passed, 15 skipped |

Nine tests red on *"The remote certificate was rejected by the provided
RemoteCertificateValidationCallback"*, in fixtures that have nothing to do with
the clock. Measured thirty days after these setups last ran: the CA said
`notAfter=Sep 12`, while the file's mtime was an hour old, because the script
rewrites other things around it at every run. **Fresh timestamp, dead
certificate** — and the timestamp is what somebody checks first.

`-checkend 86400` asks whether it will still be valid tomorrow, which is the
question that was meant all along. The leaf certificates need no test of their
own: same block, same `-days`, signed by this CA, so they stand and fall with
it. Fixed in `e53e534`, and it is **D105's mistake in a second place** — there
the tests asked *which platform am I on* when they meant *can the peer reach
me*, and the two agreed until the day they did not.

#### The pin, and this one is a rule rather than a repair

Ratatoskr `ca8bce3` changed `SendEncryptedMessageAsync` from returning the
skipped devices to returning an `OmemoSent` record. XMPPConsole still ran
`foreach` over it and stopped compiling — **found here**, because this
repository builds the console against the Ratatoskr pinned *here*, two commits
ahead of the one the console pins itself. That much is the arrangement doing its
work, for the fourth time.

Then the console was repaired and its own `libs/Ratatoskr` left at `57f2a9b`,
and its gate went red on both legs:

```
Program.cs(1086,26): error CS1061: 'IReadOnlyList<OmemoSkippedDevice>'
    does not contain a definition for 'Readable'
```

**Third occurrence, same file, same direction.** D99 through
`InternalsVisibleTo`, `bbca8ae` through a signature in the fixtures, `a74a127`
through a signature in the console — and this one committed while quoting
`a74a127` in its own commit message. Three is not bad luck any more. It is a
missing rule:

> **A change that reaches across a repository boundary moves its pins in the
> same commit.** The code and the revision it was written against are one
> change. Split them and the result is the one defect that *cannot* fail where
> it was made — the other half is already present in the tree where the repair
> happened, so the build is green and the work looks finished — and that
> therefore reaches CI every time, never the author.

The check before pushing is narrow enough to actually perform: **if a diff names
an API that moved, some pin has to move with it.** Not noted for later; in the
same commit, or the commit is half of one.

Repaired in XMPPConsole `e359623` with the three revisions this repository had
*already* measured rather than a guessed combination, and verified in
**Release** — which is what the gate builds, and the one thing the earlier
measurement had not covered: 0 errors, 29 of 29. The gitlinks were set with
`git update-index --cacheinfo` so that `libs/XMPPConsole/libs/` stayed empty; a
`submodule update` there would have produced exactly the nesting `.gitmodules`
forbids.

#### The round it came out of

Five pins forward — Hermod +57, Styx +3, Ratatoskr +3, XMPPConsole +2 — and
XMPPWebApp added as the fifth submodule, in `13bc7e5` and `195d0ee`:

| what | result |
|---|---|
| solution, all nine projects, Windows | 0 errors |
| conformance suite, Windows | 18 passed, 0 failed, 15 skipped |
| gate filter, `TestCategory!=WSL` | 2 passed, 0 skipped |
| RatatoskrTests | 1226 passed, 3 skipped |
| HermodTests | 2734 passed, 1 skipped |
| StyxTests | 489 passed, 1 skipped |
| XMPPConsole.Tests | 29 passed, 0 skipped |

4516 tests, 4496 passed, 20 skipped, none red; both gates green on both legs.

**XMPPWebApp is checked out and deliberately not in the solution.** Its csproj
names `..\..\libs\Ratatoskr` and `..\..\libs\Hermod` unconditionally, where
XMPPConsole's asks `Exists()` and falls back to the sibling. With the nested
`libs/` empty — which is what a non-recursive init leaves, and what keeps two
revisions of the library under test out of one solution — MSBuild does not fail
on that. It **skips** both references with a message, and the build then reports
452 errors about missing `Newtonsoft` and `Hermod` types. The one line naming
the cause goes by in passing; the 452 that do not are what gets shown. Joining
would take one conditional pair, a directory deeper than the console's because
its project sits under `src/`: `..\..\..\Ratatoskr\Ratatoskr\Ratatoskr.csproj`.
The frontend is not in the way — `npm ci` and `npm run build` ran here without
trouble.

*Still open:* ejabberd does not install on this machine. Its setup resolves the
package set with `apt-get install --print-uris` against the **local** index, and
on a WSL whose index is a month old that names `libodbc2_2.3.12-2`, which the
mirror has since replaced. wget answers 404 and the script stops with exit 8 —
correctly, but `-q` swallows the one line that says why, so it reads as a run
that simply ended. Nine of the fifteen skips above are that.

*Resolved in D111, and the reason it stood here at all is worth the line:* this
paragraph said `apt-get update` needed *"a root this session does not have"*,
which was false. `sudo` inside the distro wants a password; `wsl -d Debian -u
root` does not, because the user is chosen at the WSL level and never
authenticated within it. The obstacle was one command wide and had been checked
for in the wrong place.

---

### D111. Past the first message ✅ — and a mutation nobody here could see

Every OMEMO check against python-omemo was message number one of a session, and
the first message is the one place where the Double Ratchet has not yet done
anything a plain key agreement would not also have done: the first message key
comes straight out of the chain the X3DH secret starts. Agreement there says
nothing about whether the two sides step the chain the same way afterwards.

Two tests past that point, and one new oracle mode to make them possible.

| test | what it asks the reference |
|---|---|
| `TheReferenceReadsASecondMessageInTheSameSession` | two messages in a row, one session — the chain key has to have stepped the same way on both sides, and the header counter has to say which message this is |
| `AUsedPreKeyIsNotHandedOutASecondTime` | two sessions on two **named** prekeys, then the first message again byte for byte |

`continue` loads an existing session and decrypts into it, where `decrypt`
builds one. `decrypt` now also stores the session and books out the one-time
prekey it consumed — both of which a correct responder owes, and neither of
which anybody needed while every message was the first.

**One expectation was written before it was measured, and the measurement won.**
The replay test first said the reference would still decrypt and merely report
the prekey as already consumed, because `hide_pre_key` promises to *"keep the
pre key for cryptographic operations"*. It does not work out that way:
`build_session_passive` resolves the id against the **visible** prekeys, and
hiding takes it out of exactly that set, so the replay never reaches decryption
at all —

```
KeyExchangeFailed: No pre key with id 1 known.
```

— which is the stronger property, and the assertion now follows the measurement
rather than the other way round. Worth keeping because the weaker version would
also have gone green, and would have recorded a promise the library does not
make.

#### The mutation series, and the third one is the point

| mutation | conformance suite | RatatoskrTests |
|---|---|---|
| `SendCount++` removed — the header counter never advances | second-message test only | **6 red** |
| chain step `0x02` → `0x03` — the next chain key is wrong, consistently on both our sides | second-message test only, message 1 still green | **1 red** |
| X3DH reports one prekey id and computes the fourth DH with another | prekey test only | **0 red** |

The first two belong here because they say the new coverage overlaps with what
already existed, and that is worth knowing rather than hiding. The counter is
caught six times over by the library's own tests. The chain constant is caught
by `TheChainStep_MatchesTheSpecificationLiterally` — which is this plan's own
rule *compute against published vectors, not against oneself* working exactly as
it was meant to: a test written against the specification rather than against
agreement, and the only one of 1229 that sees it.

**The third is invisible to all 1229.** Id and key disagree, both our own sides
agree with themselves, the arithmetic comes out, and nothing in this house can
tell. It is the D62 to D65 class once more, and it needed a store nobody here
wrote to notice.

It also needed the prekey to be **named**. `X3DH.Initiate` takes one by itself
otherwise, and what it takes is the first — where id and key happen to match, so
the defect passes the older tests untouched. A test that had opened its sessions
the convenient way would have been green under this mutation and would have
looked like coverage.

#### The far sides, and a root this session did have after all

D110 left ejabberd unusable here: its setup resolves the package set with
`apt-get install --print-uris` against the local index, a month-old index names
`libodbc2_2.3.12-2`, the mirror has replaced it, wget answers 404. That entry
says `apt-get update` *"needs a root this session does not have"*, and that was
wrong — `sudo` wants a password, but `wsl -d Debian -u root` does not, because
the user is chosen at the WSL level and never authenticated inside the distro.
One command, and the whole thing was available the entire time.

With both far sides up, the certificate fix of `e53e534` is confirmed on the
second setup as well: ejabberd minted a fresh chain too, where `e53e534` could
only record it for Prosody.

| what | result |
|---|---|
| **conformance suite, Debian 13** | **35 passed, 0 skipped** |
| conformance suite, Windows | 29 passed, 0 failed, 6 skipped |
| gate filter, both platforms | 2 passed, 0 skipped |
| RatatoskrTests | 1226 passed, 3 skipped |
| HermodTests | 2734 passed, 1 skipped |
| StyxTests | 489 passed, 1 skipped |
| XMPPWebApp.Tests | 123 passed, 5 skipped (Debian: 128, 0) |
| XMPPConsole.Tests | 29 passed, 0 skipped |

The six skipped under Windows are the inbound tests of D109, unchanged. 35 of 35
is against Prosody 13, ejabberd 24.12 and both Python oracles.

**And the count moved three expectations, which went in the same commit rather
than the next one.** `nightly.yml` said 33 tests in two places and `ci.yml` said
27 and 29; they now say 35 and 33. That is not a pin, but it is the shape D110
describes — a figure that holds only until somebody moves the thing it counts —
and the discipline is the same one. The nightly's figure now names the revision
it was taken at, as Ratatoskr's gained the same day and for the same reason: a
count that says nothing about when it was measured cannot be told apart from one
that has gone stale.

---

### D112. Six more questions, six mutations, and none of them blind ✅

D111 ended with two OMEMO checks past the first message of a session. Four more
followed, and they finish the list that entry opened.

| test | what it asks |
|---|---|
| `TheReferenceReadsMessagesThatArriveOutOfOrder` | three messages handed over as 1, 3, 2 — the key for the one stepped over has to be set aside and still be there |
| `BothSidesOpeningAtOnceLeavesBothMessagesReadable` | our key exchange arrives at a device already talking to us, and both messages stay readable |
| `AnEmptyKeyTransportOpensASessionWeCanAnswerIn` | a key exchange carrying nothing at all, and an answer in the session it opened |
| `OneMessageReachesEveryDeviceAndNamesTheOneItCannot` | one payload, four devices, three entries that are not interchangeable, and the fourth named in `Skipped` |
| `AForeignMessageNamingAnotherSenderIsRefused` | a message the reference really encrypted, with an envelope naming somebody else — refused |

The fan-out is the first check of `OmemoManager.EncryptAsync` against anything
foreign at all. Everything before it went through the primitives and built the
fan-out by hand, one session at a time — which is precisely the part the manager
does and a hand-built test cannot reach. And `Skipped` had never been looked at
from outside this house: it is what `ca8bce3` added to
`SendEncryptedMessageAsync`, and what a sender is told when three of four devices
cannot read along.

#### The one that runs the other way round

`AForeignMessageNamingAnotherSenderIsRefused` asks *us* to refuse, and the
oracle's own preface says why it has to: python-omemo *"leaves the SCE envelope
to the application using it"*. There is nobody over there to reject a forged
affix, so asking the reference to do it would have measured a check that does
not exist.

What the far side supplies is the other half. The envelope is written here,
handed over as plaintext, and comes back inside a real key exchange with a real
ratchet and a real payload cipher; `DecryptAsync` has to get through all of that
and still throw it away. **The check is ours either way — the path to it is not.**
A check that sits in a helper and is skipped in the real decryption, or that
compares the wrong one of the two senders the envelope carries, passes a test
handing the checker a hand-built element and fails this one.

#### The mutation series

| mutation | conformance | RatatoskrTests |
|---|---|---|
| `SendCount++` removed | second message + out of order | 6 red |
| `X3DH.Accept` drops the one-time prekey from the fourth DH | we-can-read + collision + empty | 15 red |
| the DH turn keeps the old ratchet key instead of a fresh one | empty only | 5 red |
| a device that could not be reached is dropped instead of named | fan-out only | **2 red** |
| every session is built against device 1 while the entry keeps its own number | fan-out only | 14 red |
| `TryRead` gets `null` instead of the sender, so the envelope's name is not compared | affix only | **1 red** |

Six mutations, all struck down, and each lands where it should — the third on
the only test of the ten that answers back, the sixth on the only one that
refuses.

**And none of them is invisible to the library's own suite.** That is the plain
difference from D111, where the third mutation was seen by no self-test at all,
and it is worth stating rather than leaving to be inferred from a table nobody
re-reads. These five tests did not open a blind spot.

What they did is thinner and still worth the run. Two of the six are caught by
**one** self-test and by **two** — the affix by `AForwardedMessage_IsRefused`
alone, the skipped-device list by a pair. For the property XEP-0420 exists to
provide, one test of 1229 is not a blind spot but it is a single point of
failure, and until now nothing outside this house had been involved in asking at
all. The value of this batch is coverage that does not rest on somebody having
anticipated the right defect: a self-test finds what it was written to look for,
and a far side finds what it finds.

#### One number that did not move

The suite went 35 → 38 → 39 → 40 across these three commits, and the package
list underneath it did not move once. All nine tests since D107 came out of new
modes in an oracle that was already installed — `continue`, then `empty` and a
state for `encrypt`, then a device id for `bundle`. Recorded in `nightly.yml`
beside the count, because the obvious question at the next step is what else has
to be installed for it, and the answer has so far been nothing.

The expected counts moved in the same commit as the tests each time, which is
D110's rule applied to something that is not a pin.

| what | result |
|---|---|
| **conformance suite, Debian 13** | **40 passed, 0 skipped** |
| conformance suite, Windows | 34 passed, 0 failed, 6 skipped |
| gate filter, both platforms | 2 passed, 0 skipped |
| RatatoskrTests | 1226 passed, 3 skipped |

The six skipped under Windows are the inbound tests of D109, unchanged since it
was written.

*Still open from the list D111 started:* nothing. What is left is the question
that list did not contain — whether `OmemoManager` behaves under a far side that
answers slowly or not at all, which is a different kind of test and wants a
different kind of oracle.

---

### D113. Working and unannounced ✅ — the library opens for somebody else's protocol

Four changes that do not look related, and one sentence they all turn out to be
about: **nothing here was broken. Everything worked, and nobody was told.**

| | what worked, and who never heard of it |
|---|---|
| XMPPConsole | refused every message from a device whose identity key had changed — correctly — and said nothing. The contact simply stopped arriving |
| the new IQ handler | answers perfectly without its disco announcement, and no peer ever sends it a request |
| XMPPWebApp | the fifth submodule since `13bc7e5`, in the solution since `a6f27cd`, and absent from this repository's README for a month |

Three different repositories, three different mechanisms, and in each case a
green build. That is the shape worth naming, because it is not caught by asking
*does it work*.

#### The console had taken a trade it was not paying for

Ratatoskr raises `OnOmemoIdentityChanged` when a device that has written before
reports with a different identity key; its message is refused, and this event is
the only place that says so. The console did not listen. Its own event
documentation had the sentence already: *"A user interface that ignores it has
taken the trade without paying for it."*

That trade is what blind trust is. Trusting a new device without a comparison —
the default here and the only trust model that gets used — buys the first
message against one promise: that a change afterwards is noticed. Unkept, a
contact who reinstalls just goes quiet, which from this end is indistinguishable
from them having nothing to say.

Fixed in XMPPConsole `12661d1`, with both fingerprints and the one on file
first, because that is the one somebody may have compared. There is still no way
to *accept* a new key, and no command for it: a new installation and somebody in
between look alike from here, so whoever wants the device back deletes the store
and loses every other comparison with it. That price is the honest one.

#### The library was closed, and now is not

Every IQ ran through a chain of checks, one per implemented XEP, and whatever
none of them claimed was refused with `<service-unavailable/>` — right by RFC
6120 §8.4, and final. Sending was closed too: `SendIqAsync` was private, so every
request belonged to a named XEP. A protocol outside the catalogue — which is
what the OCA and e-mobility work needs, and the reason the point stood in
*Optional* at all — had no way in.

```csharp
client.RegisterIqHandler("urn:example:measurements:1", "measure",
                         async (request, from, ct) => Answer(request));

var answer = await client.SendIqAsync(peer, "get", payload);
```

Registered by namespace **and** element, consulted **last** so a registration
cannot take a XEP over. `null` answers with an empty result; throwing answers
`<internal-server-error/>`, because §8.2.3 wants an answer to every request and
the silence costs more than the error — the peer waits into its timeout, and
against a server that can take the session with it.

**Three mutations, all struck down, one test each:**

| mutation | red |
|---|---|
| the namespace is not added to the disco feature list | `TheNamespaceIsAnnouncedAndTakenBackAgain` |
| the dispatch matches the element and ignores the namespace | `AnUnregisteredNamespaceIsStillRefused` |
| a handler that throws is left unanswered | `AHandlerThatThrowsStillAnswers` |

**The first one is the entry.** Under it the other four tests stay green: the
handler is reached, it answers, everything works — and XEP-0030 is how a peer
learns the request may be asked, so nobody would ever send one. A handler nobody
is told about is indistinguishable from a handler that works, and the only thing
that tells them apart is a test that looks at the announcement rather than at
the answer.

The third took ten seconds to fail rather than one. That is the timeout it
exists to prevent, measured.

#### What the tests found, and it was not in the new code

The first two tests failed with `<service-unavailable/>` stamped from the
recipient's own JID — which reads as *the handler was not found*. It was not
found because the stanza never arrived: `DeliverIqLocallyAsync` delivers only
when the two sessions share presence, and two freshly created accounts do not.
The server is right, and the failure is **indistinguishable from the one under
test**. The fixture now says `MakeContacts` and says why.

And the control test had been passing through that same hole.
`AnUnregisteredNamespaceIsStillRefused` exists so that a dispatch answering
everything cannot pass — and it was green because the *server* refused the
request, not because our side did. It took the two failing tests beside it to
ask the question. A control that is green for the wrong reason is worse than no
control, because it is counted.

#### A number measured rather than guessed, and a commit message corrected

`e1cff72` pinned the new library and argued why Ratatoskr's expected counts were
*not* moving with it. That was half right. They had to follow — D110's rule does
not care that the thing is a count rather than a pin — but the Windows figure
was in hand from a local run and the Debian one was not, and "+2 on Debian" is a
pattern this suite happens to follow, not a measurement. Putting it in would
have made a number up in the one place whose whole job is to be checkable.

So: CI run `34972234950` at `cff1fdc`, both legs read, **1234 total — 1231
passed with 3 skipped on Windows, 1233 with 1 on Debian** — written down in
`54d4718`. One commit later than the change, on purpose and said so.

#### The round

| what | result |
|---|---|
| solution, eleven projects, Windows | 0 errors |
| RatatoskrTests | 1231 passed, 3 skipped (Debian: 1233, 1) |
| XMPPConsole.Tests | 29 passed, 0 skipped, Debug and Release |
| conformance suite, Debian 13 | 40 passed, 0 skipped |

Six stale places in this repository's README are corrected in `4951b69`, and the
documentation of all four repositories now matches what they do — including the
two things that are honest rather than flattering: an incoming encrypted message
reaches the console without its device rating, and building this solution needs
npm since XMPPWebApp joined it.

*Open, and not chased here:*
`FatalStreamError_IsReportedAndStopsReconnecting` failed once in a full run,
passed 3 of 3 in isolation and was green in a second full run. It lies in stream
errors and reconnection, which none of this touches. It is written down rather
than shrugged off because of what this plan's own history says about flaky
candidates: of the four in D7 to D9, three were real defects in the code.

> Chased in **D115**, and "stream errors and reconnection" was half of it: the
> reconnect was never the part that failed. The report does not arrive at all.
> Reproduced 3 of 22 under load, unexplained after some 150 further runs — and
> two real defects in that same path turned up on the way.

---

### D114. The far side did not have to be a server ✅ — replies, and who counts the characters

XEP-0461 stood in *Optional* with a reason written beside it, and the reason was
mine: a reply is client-to-client, so Prosody and ejabberd carry the
`<reply/>` and the `<fallback/>` across without looking at either, and the one
lane of this suite that finds things could say nothing at all about it.

That was right about the servers and wrong about the conclusion. **The far side
did not have to be a server.** slixmpp has its own `xep_0461`, and it is a
better oracle for this than a server could ever be — because what is contested
here is not the reference. It is the number next to it.

#### The number next to it

XEP-0428 points into the body with offsets counted in **Unicode code points**
(XEP-0426). `string.Length` in .NET counts UTF-16 units.

| quotation | code points | .NET `Length` |
|---|---:|---:|
| `> Yes\n` | 6 | 6 |
| `> Sea 🌍 end\n` | 12 | 13 |
| `> 👨‍👩‍👧\n` | 7 | 10 |

For the first row every way of counting agrees, which is precisely why a suite
made of rows like it proves nothing. An implementation that writes the third
column cuts one character too many off every quotation containing an emoji —
and nothing fails, nothing logs, nothing is refused. The answer simply arrives
with its first letter missing.

Python is the useful opposite: a `str` is code points by nature, so `len()` and
slicing are the XEP-0426 answer without anybody having to decide to make them
so. slixmpp is built straight on that — `len(quoted)` into the attribute,
`body[start:end]` back out — which makes it a second opinion and not a second
copy of ours.

#### The measurement that justifies the fixture

The realistic mistake is not one half being wrong. It is **both halves wrong the
same way**, which is internally consistent: everything this house sends, this
house reads back perfectly.

| suite, under that mutation | result |
|---|---|
| Ratatoskr, 21 reply tests | 20 green — the one failure is on a constant computed by hand from the specification |
| the same, with that one assertion deleted | **all 21 green** |
| `ReplyOracleTests` | red in both directions, either way |

One hand-written `Is.EqualTo("12")` stood between this project and a green suite
over a client that mangles every quotation with an emoji in it. An assertion
like that is easy never to have written — and nothing would have looked wrong.
That is D62 to D65's finding, reproduced on purpose rather than stumbled into,
and it is the whole argument for the oracle.

#### What was built

| | |
|---|---|
| XEP-0426 | `CharacterCounting` — one screen, converting at the wire and nowhere else |
| XEP-0428 | `FallbackIndication` — which part of a body is only the duplicate |
| XEP-0461 | `MessageReply` — which message this one is about; `ReplyToAsync` to answer one that arrived |
| XEP-0359 | `StableIds`, **read only** — which of a message's names a reply may point at |
| the console | `/re <text>`, and incoming answers shown with the quotation dimmed above them |
| the oracle | `reply_oracle.py`, five checks in both directions, slixmpp from the same `fetch_oracle.py` |

XEP-0359 is read and not written on purpose: an `<origin-id/>` of ours would
repeat the `id` we just wrote, and a second copy of a number is not a second
piece of knowledge. `urn:xmpp:sid:0` is therefore not announced — section 3 has
that for entities that assign them. Reading is not optional though: a client
that sets one expects its own name back.

**Eleven mutations, all struck down**, and the one worth reading twice is the
announcement: with `urn:xmpp:reply:0` and `urn:xmpp:fallback:0` taken out of the
disco list, **twenty of the twenty-one tests stay green**. Everything works,
every answer is correct, and no peer would ever send one — because XEP-0030 is
how they learn it may be sent. That is D113's finding turning up again in a
different extension, one entry later.

#### Two holes in the tests, and they were the same hole

Two mutations found nothing in the code and something in the tests. Both times a
rule had been written out at the call site rather than in one place, so the test
checked the copy that lived in the test:

- the quotation is only cut where something is actually being answered — the
  connection decided it, the test helper decided it again, and a mutation in the
  connection changed neither;
- the body and the offsets are built together — the sending path composed them,
  and the oracle test would have composed them itself.

`QuoteRangeIn` and `Compose` exist because of that. The second is public for a
further reason, and it is the sharper one: **what a foreign implementation has
to be able to read is what this library really sends** — not something a test
assembled the same way and called equivalent.

#### Decisions that are not arithmetic

- **What gets quoted is `Text`, not `Body`.** The body of an answer still holds
  the quotation it arrived with. Quoting that carries the conversation forward
  one `>` deeper every turn; four exchanges and the message is mostly other
  people's words.
- **Line endings are settled before counting.** An XML parser turns every
  `CR LF` in text content into a single `LF` (XML 1.0 §2.11), so a quotation
  written on Windows is one character shorter at the far end than it was here —
  per line. A trap with a bias: only a machine that writes both characters can
  step into it, and the far side of every check is a Linux one.
- **In a room the `id` of the stanza is refused** (§4). Everybody present sees a
  different one, so `ReplyableId` answers null rather than naming a message that
  is a different message for every reader.
- **No reply for an encrypted message.** The `<reply/>` would sit outside the
  encryption and say who answered whom and when — the shape of a conversation,
  in clear, to anyone watching the connection. It belongs inside the XEP-0420
  envelope; until it is put there, this side offers a reply only for a message
  that was not going to be secret anyway.

#### The round

| what | result |
|---|---|
| RatatoskrTests | 1255 tests — 1252 passed with 3 skipped on Windows, 1254 with 1 on Debian |
| XMPPConsole.Tests | 29 passed, 0 skipped |
| conformance suite | 45 tests; 39 passed and 6 skipped here, and the six are the WSL inbound-federation skips this machine always has |
| `ReplyOracleTests` | 5 of 5 against slixmpp 1.17.0 |

The Debian figure comes from CI run `34978780444` and not from the "+2 on
Debian" this suite happens to follow — that is a pattern, not a measurement, and
D113 is the entry that says so. It was written down in `1f3299f`, one commit
later than the change and on purpose.

Pins moved with the code and not after it (D110): Ratatoskr `112ce3c`,
XMPPConsole `ba4710a`, both pushed before the commit that names them.

*Corrected along the way:* a submodule pin typed by hand from a short hash. The
first seven characters were right and the remaining thirty-three were invented,
and `git update-index` takes that without a word — it does not check that the
object exists. It was caught by comparing it against `rev-parse HEAD`, which is
where it should have come from in the first place.

---

### D115. The flake was chased ✅ — and what it turned up was not itself

D113 wrote down that `FatalStreamError_IsReportedAndStopsReconnecting` had
failed once in a full run, and wrote it down rather than shrugging it off
because of what this plan's own history says: of the four flaky candidates in
D7 to D9, three were real defects.

**It reproduced.** Three times in twenty-two runs of the single test beside a
second suite — which is a great deal better than "once", and immediately
narrowed the question. The signature is not what the name of the test puts
first:

```
Timeout while waiting for: the reported stream error
```

**Not the reconnect.** The connection count was never the thing that failed. The
report does not arrive at all, and the test waits out its ten seconds for
something that no longer exists.

#### Two hypotheses, measured and dropped

| what it was going to be | the experiment | outcome |
|---|---|---|
| `Kill()` closes the socket while data from the client is unread, so the reset discards what was already written | 200 stanzas into the server's receive buffer, then the error | both green — **refuted** |
| the thread pool is starved | 24 burners on 16 threads, rounds at 8 to 30 seconds instead of 4 | 0 of 16 — **refuted** |

Then roughly **a hundred and fifty further runs** under four kinds of load — one
concurrent suite, two, four concurrent hunts, the conformance suite with WSL
awake — without a single failure. So this entry claims no fix, and the sequence
matters: the first guess was wrong, the second was wrong, and both were cheap to
settle because they were written as experiments rather than as arguments.

#### What reading found instead, twice, in the same path

**A stream error nobody could read was dropped without a word.**

```csharp
case "error" when ns == StreamNamespace:
    if (StreamError.TryParse(stanza, out var e) && e is not null)
        await ProcessStreamErrorAsync(e, ct);
    return;                       // and otherwise: nothing at all
```

`TryParse` searches the raw text and has to guess at what a parser knows. Its
pattern allows letters, digits, hyphens and underscores in the prefix; an NCName
may also contain a dot. `<a.b:error>` is perfectly legal XMPP, and this branch
returned with no report, no error and no line in the log. **Of every stanza
there is, this is the one that may least disappear in silence** — after a stream
error the stream is dead, and an application that is not told waits for a
connection that is gone. Which is exactly the shape of the failure being chased,
whether or not it is its cause. It is read out of the parsed element now.

**And a surviving mutant beside it.** Drop the namespace check on the condition
and all nine other tests stay green — every one of them sends an error with
nothing in it but the condition, so taking the first child at all gives the same
answer. RFC 6120 §4.9.4 allows an application's own element there, and the
`<text/>` sits in the streams namespace itself. Read as the condition, either
gives a name `IsRecoverable` has never heard of, and that list answers `false`
to everything it does not know — on purpose, because reconnecting into an
unknown refusal is a loop. So the mistake is not a wrong word in a log: **a
`system-shutdown` the client should sit out becomes a connection it never comes
back from.**

| mutation | red |
|---|---|
| back to the raw text, dropping what it cannot read | `AStreamErrorWithAnUnusualPrefixIsStillReported` |
| the `<text/>` may become the condition | `TheConditionIsFoundWhateverElseStandsBesideIt` |
| any child counts, whatever namespace it is in | `TheConditionIsFoundWhateverElseStandsBesideIt` |

#### The test now says what happened

Three causes fit the bare timeout equally well: the frame never crossed, it
crossed and was not recognised, or the session it went to was no longer the
client's. The test records the inbound frames and, when no report comes, prints
which of the three it was, both JIDs, the state, the connection count and the
last frames from each end. It costs one subscription on a path that only runs
when the test fails.

That is **D35's answer to the flake of D34**, and D55 is what that was worth: a
question two entries could not settle was settled in one attempt, once the run
said what it had seen.

*A second data point, noted and not chased:*
`RecoverableStreamError_IsReportedButAllowsReconnect` failed once during a
mutation run, under a mutation that cannot reach it, and passed 20 of 20 in
isolation afterwards. Same fixture, same path, same signature — which reads as
one thing twice rather than two things.

#### Three faults in the measuring, and none of them in the code

Worth recording because all three are the same species as D54 and D97, and
because they were in the harness rather than in the suite — which is where they
are hardest to see.

1. A build that failed on a **file lock** counted as successful, because the
   output was filtered for `error CS` and the copy failure is `MSB3027`.
   `--no-build` then ran an assembly without the probe in it.
2. A round in which **no test ran at all** scored green: `dotnet test` reports
   success for an empty filter. Twenty-four such rounds were recorded as
   evidence before the timings gave it away — they were faster than a test
   containing a two-second delay can possibly be.
3. One mutation was marked as caught, and what had actually happened was that
   **a different, flaky test failed beside it**. The mutation could not reach
   that test. It was noticed only because the same mutation survived on the next
   run.

The first two say the same thing D101 says about the two lanes: a run that
measured nothing has to look different from a run that measured everything.

#### The round

| what | result |
|---|---|
| RatatoskrTests | 1257 tests — 1254 passed with 3 skipped on Windows |
| the hunt | 3 of 22 red under load; ~150 runs since under four kinds of load, all green |
| mutations | 3, all struck down, 2 new tests |

---

### D116. A room is not a roster ✅ — XEP-0045, and the two things one client cannot see

The largest point on the *Optional* list, and the one every other point there
was a group chat away from. What it brings is what the entry said it would: a
second presence model beside the roster, and a delivery path of its own.

#### The branch that matters more than the four files

Everything else in this library reads a presence as news about a contact and
files it in the roster. **A room sends presences of exactly the same shape that
mean something else entirely**: somebody is in a room, under a name that is
theirs only there, usually without their real address being given at all.

One missing branch and a room of fifty people becomes fifty contacts — each a
stranger, each with an address that exists nowhere outside that room, each
reported as online until somebody notices. So the question *is the sender's bare
address a room we entered* is asked before the roster ever sees the stanza — and
before the error path too, because a room that refuses a join answers with
`type='error'`, and read as a contact's presence error that is a stanza error
about a person who does not exist.

#### Five things arrive as one stanza

An `unavailable` presence from a room is somebody **leaving**, being **kicked**
(307), being **banned** (301), the service **shutting down** (332) or somebody
**renaming themselves** (303). The status codes of section 15.6 are the only
thing that tells them apart.

A client that does not read them reports all five as "you have left the room",
and drops the one thing a person actually needs — whether coming back is worth
trying. The rename is worse than a wrong label: read as a departure it empties
the room of everybody who ever changed their name.

**Twelve mutations, all struck down, 17 tests.** Two of them are the wiring and
needed a fixture of their own, because this project's test server has no room
service: the room's half of the conversation is put in by hand through the
server session, the way `ErrorHandlingTests` puts in a stream error. What is
under test there is not the room but our side of the wire.

#### And then a real room, which found two things

The reason XEP-0045 stood in *Optional* with "no far side" never applied to it —
Prosody and ejabberd both ship a room service, it simply was not switched on.
`tools/prosody/setup.sh` now runs a component, `conference.prosody.test`: a
domain beside the host, with its own name on the certificate, reached over the
WebSocket endpoint the stream-management lane already uses. No federation is
involved.

Seven rounds, and what they are worth is in the things **one client cannot
arrange at all**:

| | found |
|---|---|
| a second person in the same room | **a room a join creates is locked** until its owner configures it (section 10.1.2). From the creator's side everything looked right: in the room, owner, able to talk to themselves. The second client simply could not get in. `CreateInstantRoomAsync` is the answer, and it is the whole of the owner protocol this library speaks |
| the name a room gives a message | **no `<stanza-id/>` anywhere.** Not a fault in the reading — a property of the room: Prosody attaches one only when the room *archives*. So a room without an archive is one in which nothing can be answered, and no error says so anywhere |

The second is worth reading twice, because of what it says about D114. That
entry built `ReplyableId` to return **null** for a room message with no name of
the room's on it — reasoned from the specification, with no way to check it. A
real room service has now produced exactly that case, and the honest null was
the right answer. `muc_mam` is in the set-up since, with the reason written
beside it, so the rule itself can be measured against a room that does assign
the names.

#### What is deliberately not here

The owner's and the moderator's halves: the configuration form, destroying a
room, kicking, banning, granting voice, the affiliation lists, invitations, and
a password for a protected room. Received and reported where a room sends them;
never sent.

And the rooms **do not survive a reconnect**. That is not a gap but the truth of
it: the server dropped this client's presence, so it is in no room any more.
Whoever wants to be back in one enters it again.

#### The round

| what | result |
|---|---|
| RatatoskrTests | 1274 tests — 1271 passed with 3 skipped on Windows, 1273 with 1 on Debian (CI `34993447106`) |
| XMPPConsole.Tests | 29 passed, 0 skipped |
| conformance suite | 52 tests; 46 passed and 6 skipped here, the six being this machine's usual WSL inbound-federation skips |
| `ProsodyRoomTests` | 7 of 7 against a real room service |

In the console: `/join`, `/part`, `/rooms`, `/nick`, `/topic`, a typed line
going into the room when the conversation is one, and a refusal translated
rather than printed — a taken nickname is worth trying again with another, a ban
is not.

*Open, and named rather than done:* **ejabberd has no room service in its
set-up yet.** Its MUC is a module like Prosody's and the fixture is already
abstract — `AForeignPeerRoomTests` with a second twenty-line derived class — so
what is missing is the YAML and the certificate name, not the tests. Until then
this lane has one far side where the rest of the suite has two.

> Done straight afterwards, and it cost what the paragraph above said it would:
> `mod_muc` on a component of its own, `access_create: all` because ejabberd
> restricts room creation to an access rule rather than to an account, the
> second name on the certificate, and a twenty-line derived class. Seven of
> seven, first try.
>
> **And the two services agree** — on the lock, and on attaching a
> `<stanza-id/>` once the room archives. Which is worth more than it looks: with
> one counterpart, agreement and correctness are indistinguishable. Two that
> were written by different people and agree is the first evidence that what
> this client does is the thing the specification asks for, rather than the
> thing Prosody happens to accept.

---

### D117. The codes now come from somewhere ✅ — moderating a room, and being asked into one

D116 built the half of XEP-0045 one can do alone and read the status codes that
tell a departure from a kick, a ban and a room shutting down. Every one of those
codes was checked against a stanza this project had written itself, for a plain
reason: **a client cannot kick itself.**

This entry is what removes that. With a second person in the room and a way to
throw them out, 307 and 301 arrive from a service instead of from a test fixture.

#### One takes a nickname, the other an address

| | names | because |
|---|---|---|
| kick (§9.2) | a **nickname** | a role lasts for the visit, and inside the visit a nickname identifies somebody |
| ban (§9.1) | a **real address** | an affiliation outlives the visit, and outside it a nickname identifies nobody |

That asymmetry is not syntax. It has a consequence a library cannot paper over:
a semi-anonymous room gives real addresses to its **moderators only**, so
`BanAsync` can fail for a reason that has nothing to do with permissions — there
was nothing to name. `MucOccupant.RealJid` being null is where that shows, and
the conformance test therefore asks the question one cannot ask from one side:
does the service give the moderator that address at all. Both do.

#### Moderating is a request, not an announcement

Everything else a client does with a room is a presence or a message, and
nobody answers those. A kick either happened or was refused, and that difference
exists only as an IQ result or an IQ error — so the manager got a second
delegate for asking. **Not being a moderator is the ordinary case**, and a
client that does not look reports success for something that did not happen: the
person is still in the room and the interface says otherwise.

#### An invitation is the one thing a room says about a room one is not in

Everything else from a room is recognised by asking whether this client entered
it. For an invitation the answer is always *no* — so it has to be read **before**
that question is asked. A client that gets the order wrong can never be invited
anywhere, and nothing about it looks broken.

#### And the second far side paid for itself again

D116 added ejabberd and got agreement — on the lock, and on the `<stanza-id/>`.
This time it disagreed:

| | the inviter, in `&lt;invite from=…&gt;` |
|---|---|
| ejabberd | `alice@ejabberd.test/home` — the real address, as the example in §7.8.2 prints |
| Prosody | `room@conference/alice` — the **occupant** address: who asked, without who that is |

For a semi-anonymous room Prosody's is the more careful answer and ejabberd's is
what the specification shows. **Neither breaks a refusal**, because the room
routes it either way. What breaks is a client that assumes one of them — it will
either show a room address where a person belongs, or treat a perfectly good
invitation as malformed. My test assumed the real address, which is how this was
found: it passed against ejabberd and failed against Prosody.

So the shape is **reported rather than normalised**:
`MucInvitation.FromAnOccupantAddress` says which one arrived, and the conformance
test now asks what actually matters — that the address identifies the inviter and
is not the bare room, since a refusal addressed there reaches nobody.

**This is the second time in two entries that a lone far side would have been
enough to be wrong with.** One counterpart agreeing proves nothing; two
disagreeing is information.

#### The round

| what | result |
|---|---|
| mutations | 6, all struck down — 18 for XEP-0045 in all |
| RatatoskrTests | 1280 tests — 1277 passed with 3 skipped on Windows |
| conformance suite | 65 tests; 59 passed and 6 skipped here, the six being this machine's usual WSL inbound-federation skips |
| room lane | 10 rounds × 2 services, all green |

#### The console, and the thing that was arriving unseen

The commands followed in XMPPConsole `6bf5155` — `/invite`, `/decline`, `/kick`,
`/ban`, `/voice` — and one part of that was worse than a missing command.
**An invitation arrived, was parsed correctly, and vanished.**
`OnRoomInvitation` was raised and nobody listened.

That is D113's finding turning up in the repository D113 was about, and it costs
more here than the console's silence about a changed identity key did: an
invitation is the only thing a room says about a room one is *not* in — the only
way to hear that a room exists at all.

Two places where the console now says something instead of failing:

- **`/ban` takes a nickname and needs an address.** It looks the nickname up,
  and when the room never gave a real address it says *that* rather than
  "refused". A missing name and a missing permission are different problems and
  only one of them is the user's.
- **Who invited you** is printed as `alice (in the room)` when the service sent
  an occupant address, rather than as a room address where a person belongs.

*Still not here:* the configuration form, destroying a room, and a password for
a protected room — an invitation carrying one says so instead of failing
silently. The affiliation lists (who is a member, who is banned) are set but
never read back.

*And named rather than done:* **XMPPWebApp knows nothing of any of this.** It
archives `XMPPMessage.Body`, so a reply arrives there with its quoted lines
still in it — the duplicate XEP-0428 exists to let a client hide, which the
console stopped showing in D114. That one is small. Rooms are not: the web app
keeps a conversation list, an archive and a front end, and a room touches all
three with a second kind of conversation, a nickname model and an occupant
list. It is the same second-presence-model problem one layer up, in a user
interface.

---

### D118. A message that is not news ✅ — the archive, and a test that was green for the wrong reason

XEP-0313 was the ripest thing left on *Optional*, and its argument had moved
twice. It stood there as "the counter-question to XEP-0013" (D37); then D116
found that a room assigns a `<stanza-id/>` **only when it archives**, so
archiving went into both set-ups for the sake of replies; and by then the far
side was already running, unused, in two versions.

#### The shape is the whole difficulty

**The results do not come back in the answer.** They arrive first, as
ordinary-looking messages carrying a `<result/>`, and the answer to the query
only says they are all there now.

So every one of them has to reach the archive and go **no further**. A client
that hands them on replays its own history as new arrivals every time somebody
opens a conversation — and does it convincingly, because each of them really is
a message that really was sent.

That is the same trap as the room presences of D116, and it fails more
plausibly: an occupant that wrongly becomes a contact looks odd; a replayed
conversation looks like a conversation.

Three more that are decisions rather than parsing:

- **The time comes out of the `<delay/>` and nowhere else.** For anything out of
  an archive the moment of arrival is now, and now is not when it was said. A
  result without a stamp is refused rather than filed under today — wrong and
  looking right is worse than missing.
- **An empty `<before/>` is the last page**; leaving it out asks for the oldest
  there are. Both are valid queries and only one of them is what opening a
  conversation wants.
- **A refusal is null and an empty archive is an empty page.** One has answered
  and the other has not, and a caller deciding whether to ask again needs the
  difference.

#### Two mutations survived, and both were faults in the tests

| survivor | why |
|---|---|
| the archive branch removed from the connection | the negative wiring test stayed green — a result carries its message inside a `<forwarded/>`, and the rule that only direct children count (D59) already stops it being read as one. **The replay it was written against could not happen that way.** |
| the archive's own id not used | the test data had no `id` on the carrying stanza, which a real archive always sets |

The first is the interesting one. What the branch actually buys is not that a
result fails to become a message — something else already saw to that — but
that it **reaches the query at all**. Without it every archive answers empty,
and one that kept a year of conversation looks like one that kept nothing. A
negative test cannot see that.

#### Where a positive test belongs

The obvious fix was a positive wiring test: put a result in over the wire, see
it come back from the query. It was written, and taken out again.

A query needs an answer, and **this project's test server keeps no archive** —
it refuses the query, correctly. That refusal and the result put in by hand are
then two stanzas racing to the same client. Green in isolation, red in a full
run, which is the worst of both.

It is not needed. With the branch removed, the room-archive rounds against
Prosody and ejabberd go red — measured, not assumed. **A positive test belongs
where the far side can play its part**, and a fixture that has to invent the
far side can only ask negative questions honestly.

#### And one test that was measuring the wrong thing

`AnArchiveOfOnesOwnKeepsWhatWasSaid` said a message and demanded to find it. It
failed against both services, for two entirely different reasons: **Prosody
delivered it and archived nothing; ejabberd never delivered it at all.**

Neither is a fault here. What a server keeps for an account — for whom, for how
long, whether at all — is its policy, and Prosody's default of keeping only what
was exchanged with somebody in the roster is the careful one. A test that
insists on a particular answer there is a test of the configuration somebody
wrote for it, dressed up as conformance.

So it asks what is ours: that the query is well formed and the answer readable.
An empty page is an answer. The room-archive rounds say what happens to real
entries, against an archive that definitely has some.

*(Wrong, and corrected in D150: Prosody had archived it, and this client threw
the results away.)*

#### The round

| what | result |
|---|---|
| mutations | 8, all struck down — after the two survivors got the tests they needed |
| RatatoskrTests | 1290 tests — 1287 passed with 3 skipped on Windows, 1289 with 1 on Debian (CI `35021795045`) |
| conformance suite | 71 tests; 65 passed and 6 skipped here |
| room and archive lane | 13 rounds × 2 services |

*Also in this entry:* the console caught up with D117 (`/invite`, `/decline`,
`/kick`, `/ban`, `/voice`), and **an invitation that had been arriving unseen** —
raised, parsed, and dropped because nothing listened. And XMPPWebApp stopped
archiving an answer together with the text it answers; its page shows the
quotation above the line instead, which is not optional, because the body no
longer carries it.

#### And then I did it again

The archive went into the library and **neither client asked it anything** —
the third time in this stretch that something worked and nobody was told, two
entries after naming the pattern.

- **The console** (`345d82f`): `/history`, and the last ten lines of a room
  shown while entering it, because walking into a room and seeing nothing is
  walking in blind. A room that keeps no archive now says so *and says what
  follows*: without an archive there is no name for a reply to point at, so
  `/re` cannot work there either. D116 found that the hard way; the console
  passes it on.
- **The web app** (`962f25f`): the server's archive is read once a connection
  comes up and filled in behind what is on disk. Until now a conversation held
  only what happened while the process was running — anything said on another
  device was simply not there.

And **the trap reappeared one layer up.** `AddIncoming` counts every message
unread, so fifty lines somebody read last year on another device would have
arrived as fifty new ones with a badge on the conversation. That is letting an
archive travel as news again, this time in front of a person rather than in the
stanza path. The store takes an `Archived` flag now.

*Still not here:* archive preferences (which conversations a server should
keep), asking the web app's archive for older pages on demand, and rooms in the
web app — the protocol is in Ratatoskr, but its conversation list, archive and
screen are built for two people talking.

---

### D119. The half that is not XMPP ✅ — file uploads, and a line ending nobody sees

XEP-0363 was the last thing on *Optional* with a far side already in the
building. Both services ship an upload module; like MUC before it, it only had
to be switched on — one component on Prosody, one entry under
`request_handlers` on ejabberd, and both serve the files on the port that
already carries the WebSocket.

#### The two halves have opposite rules

**The PUT is authorised and the GET must be anonymous.** Not a compromise: the
person a file is sent to is usually on another server and has no account here,
so there is nobody for the download to identify itself as. What keeps the file
private is that the address cannot be guessed, which is also why it may never
travel over anything but HTTPS — and why XEP-0454 puts its key in the
fragment. The URL *is* the secret.

The upload is the other way round, and getting it wrong makes an open drop box
for the whole internet. So two of the nine rounds **go round our own client on
purpose** and send the PUT by hand: our code only ever sends to an address it
was handed, so it cannot ask the question at all.

| asked by hand | Prosody | ejabberd |
|---|---|---|
| PUT at an address never handed out | 4xx | 4xx |
| the same address with a real slot's token | 4xx | 4xx |
| a thousand times the length the slot was for | 4xx | 4xx |

The second row is the interesting one: it tells a service that checks *whether*
there is a token from one that checks the token belongs to **this** slot. The
two implementations are about as far apart as they get here — Prosody signs
a JWT naming the slot, the size and the uploader; ejabberd keeps the slot and
the URL is the whole credential — and both answer all three the same way.

#### Ten mutations never ran, and nothing said so

The first mutation round reported six results and ten aborts. **Every new file
had been written with LF line endings while the whole repository uses CRLF.**
Nothing notices: the compiler does not care, and `.gitattributes` has a rule for
`*.sh` and none for `*.cs`. It only surfaced because the mutation harness
matches source text by hand, and an anchor converted to CRLF found nothing.

Had the harness counted an abort as a pass, this entry would have claimed
sixteen mutations struck down on the strength of six. That is the same species
as D54, D97 and D101: **a run that measured nothing must not look like one that
measured everything.** It printed `ABBRUCH: 0 Treffer statt 1` per mutation
because a previous round had been caught by exactly this and taught it to say so.

#### Four survivors, and each said something different

| survivor | what it turned out to be |
|---|---|
| a refused PUT counted as an upload | **nothing had ever failed.** A well-behaved service grants the slot and then takes the file, so no round had seen the two come apart |
| a refused download taken for the file | the same shape one step on: an error page is bytes, and bytes are what the caller asked for |
| `Child` swapped for `Descendants` on the attachment | **masked by a second rule.** The forwarded address disagreed with the outer body, so the agreement check refused it and the direct-child rule was never reached |
| the size written in the current culture | **there is nothing to catch.** `Int64.ToString(provider)` is `ToString("G", provider)`, and "G" on an integer writes no group separators in any culture: a German one gives 1048576, not "1.048.576" |

The first two needed a far side that misbehaves, and no real one does — so the
HTTP handler became a constructor parameter and a fixture answers 403 and 404.
The third needed a case where the two rules disagree: a message that forwards
somebody else's file message *and writes the same address in its own body*.
Both rules are worth having; a test that cannot say which one is working is not.

The fourth is the one to keep honest about. It was written as a culture test,
with a comment about German thousands separators — and the comment was
simply false. The test set `de-DE` and passed with the mutation in place, which
is the measurement. The invariant culture stays, because it is right in
principle and costs nothing; the claim beside it does not. **It is the one
mutation here that survives, and it survives because it changes nothing.**

#### And a slash that means two things

CI found one the mutations could not, and it was not a test that was wrong.
`ASlotWithoutBothAddressesIsNotUsable` checked that a relative address is
refused, passed on Windows, and went red on Debian:

```
Expected: null
But was:  <UploadSlot { PutUrl = file:///p, GetUrl = file:///g }>
```

`Uri.TryCreate("/p", UriKind.Absolute, ...)` **fails on Windows and succeeds on
Linux**, where a leading slash is an absolute path and the result is
`file:///p`. The check asked whether the address was absolute, and on one of the
two platforms it was.

What it would have cost is not a confusing error. The GET reads and the PUT
writes: a service handing out a `file://` slot could have had the client read a
file off its own disk and pass the bytes to whoever asked for the upload, or
write one onto it. So the reading now takes `http` and `https` and nothing else
— an allow-list, because the list of URI schemes grows and the list of ones that
belong in a slot does not.

That it ought to be `https` in particular is asked of the real services in round
three rather than enforced here, where it would rule out a deployment nobody
here has seen.

**The second platform is the whole reason this was found**, and it is the same
argument as the second server: where one of them and this code happen to agree,
nothing tells agreement from correctness.

#### And one thing the far sides could not have told us

The mutation that removes the walk through `disco#items` goes red against both
services, because both put the upload service on a component. A client that
only ever reads its own server's `disco#info` finds neither — and a client
that guesses at `upload.` plus the domain works against both of these and
against nothing else. The specification's walk is the only one that is not luck.

#### The round

| what | result |
|---|---|
| mutations | 16, **15 struck down**; the survivor is vacuous and named above |
| RatatoskrTests | 1310 tests — 1307 passed, 3 skipped on Windows |
| conformance suite | 89 tests; 83 passed and 6 skipped here (the inbound lane needs WSL) |
| upload lane | 9 rounds × 2 services |

*Also in this entry:* `AForeignPeerRoomTests` gave up its connection scaffolding
to a new `AForeignPeerTests`. A base class called "room" that a test about file
uploads inherits from is a name that has stopped being true.

*Still not here:* the **serving** half — handing out slots and taking files is
a service, not a client, and our own test server has no `disco#items` at all to
announce one with. And the sending half of XEP-0454: a file can now be put
somewhere, and `AesGcmUrl` can still only decrypt one somebody else encrypted.

---

### D120. One listener, two paths ✅ — the WebSocket moves onto the HTTP server

D119 ended with a recommendation: the port is worth doing, **but not in that
move** — it is the one transport everything here rides on, and a red test
afterwards could not be told apart from a fault in XEP-0363. This is that move,
on its own, and the recommendation turned out to be the right one for a reason
nobody had guessed: it went red three times, and every time in Hermod.

#### The hook was already there

Not a rewrite. Three facts, measured before anything was touched:

- `HTTPServer` already hands the raw stream to the handler
  (`Request.NetworkStream = Stream`), which is exactly what an upgrade needs.
- `AHTTPServer` and `AWebSocketServer` both descend from `ATCPServer`.
- `WebSocketFrame` is already free of the server — `TryParse` plus static
  builders — so the framing did not have to move at all.

And there was already a pattern for handing a connection away: the SSE worker,
which writes a response, keeps the stream open and lets somebody else speak.
`HTTPResponse.UpgradeWorker` is the same shape with one difference — it runs
**instead of** sending the response, because the answer to an upgrade carries
the `Sec-WebSocket-Accept` and the negotiated extensions, and the HTTP layer
knows neither.

#### The handshake is not duplicated, and that decided the design

The first sketch was to validate the upgrade in the HTTP handler and tell the
WebSocket loop it was already past the handshake. That means a second
implementation of RFC 6455 section 4.2.1 in a codebase that already has one —
and it is the part that refuses connections for a living.

So instead the request goes back in as bytes and the existing loop parses it,
validates it, negotiates and writes the 101 itself. One path, once.

The first attempt at that handed the bytes to the loop as a starting buffer, and
it did not work: the loop rebuilds its buffer from what it has just read, so the
seed is gone at the first iteration — and seeding what is *left over* does not
help either, because nothing is processed until a read returns and a client
waiting for a 101 sends nothing. `PrefixedStream` puts the request in front of
the stream instead, which leaves the loop byte for byte as it was. That matters:
it is the only version the 61 existing WebSocket tests have ever exercised.

#### Three faults, and none of them was visible before

| what | how it showed |
|---|---|
| a closed connection left its pending read in place | **ten seconds** between `Kill()` and the server noticing — the next ping interval. A server that had just thrown somebody off still believed they were connected |
| `TcpClient.GetStream()` does not own the socket | closing the stream left the connection standing. After an upgrade the far side noticed **nothing at all** |
| the same, for every `Connection: close` | a second request on the same client hung until its hundred-second timeout |

The second and third are one fault seen twice, and the second time is the
instructive one: it had been there all along, under every `Connection: close`
this server has ever sent, and nothing noticed because **the far side usually
closes too**. It took a case where somebody was left waiting — a client that had
just been told why it was being thrown off and never saw the line go.

All three were found by tests that have nothing to do with either change: two
about stream resumption and authentication throttling, one about a slot that had
been used twice.

#### And one that is not caught where it belongs

**The socket close is Hermod's behaviour and no Hermod test catches it.**
Measured, not assumed: with the close mutated away, all six of the new rounds
stay green — including one written specifically for it, which closes from
inside its own message handler exactly as XMPP does. What goes red is
Ratatoskr's suite.

It is written down here rather than left to be found because a library whose
behaviour is only held by a consumer drifts, and the day somebody tidies that
close away, the failure will appear in a different repository.

#### And then the other half of D119

With one listener there was somewhere to put `/upload`, so the **serving** half
of XEP-0363 exists now: `upload.<domain>`, a component, announced through
`disco#items` — which this server had none of at all, although its `disco#info`
announced the feature. That is the one combination there must not be, and it
went unnoticed because nothing here had ever needed listing.

A slot is treated as the capability it is: thirty-two bytes from the
cryptographic generator, good once, for the announced size, for five minutes.
The four refusals are the same four that D119 asks of Prosody and ejabberd,
turned around — there whether a foreign service refuses what it should, here
whether ours does. And what comes back out is served with `nosniff`, a content
policy and a download disposition for anything but pictures, sound, film and
plain text: an upload service hands out strangers' files under its own name,
which makes an uploaded page a script on its own origin.

Switched off by default. A server that takes files keeps them, and that is not
something to start doing because somebody built a test server.

#### The round

| what | result |
|---|---|
| HermodTests | 2741 tests, 2737 passed, 1 skipped — the 3 failures are the chain-selector ones, red before this change and measured so by stashing it |
| RatatoskrTests | 1320 tests — 1317 passed, 3 skipped. **Every one of the 1310 that existed before passes on the moved transport** |
| conformance suite | 89 tests, unchanged by this |
| new rounds | 6 for the arrangement, 10 for the upload service |

*Also in this entry:* `/ws/` became `/xmpp`. RFC 7395 lays down no path at all;
naming the transport was the wrong half on a server that now serves two things.

*Not from this change:* `AnInvitationReachesSomebodyWhoIsNotInTheRoom` fails
against the local ejabberd and passes against Prosody. It fails with the whole
change stashed as well, and the nightly on a fresh container answers 89 of 89 —
so it is this machine's ejabberd spool and not the code. Worth naming rather
than leaving in the log: a red test nobody explains is one the next person has
to explain again.

---

### D121. The half that had nowhere to go ✅ — XEP-0454 can write now

`AesGcmUrl` could read an encrypted file since D69 and not write one. The reason
it stayed that way for fifty entries was never the cryptography: **there was
nowhere to put the ciphertext.** Since D119 and D120 there are three places.

#### Two gaps that turn out to be one

The oracle had an `encrypt` mode and no `decrypt`; we had a `Decrypt` and no
`Encrypt`. So every round in `AesGcmUrlOracleTests` asked the same question —
**do we read what pyca wrote** — and the other one could not be asked at all.

That is the easy half, and it is worth being precise about why. An
implementation can read everything the reference writes and still write
something the reference cannot read: the tag appended where it does not belong,
the fragment in the other order, an IV of the wrong length. Nobody notices,
because the only reader ever tried is the one that wrote it. **That is D62 to
D65 in one sentence**, and the fixture built to prevent it was itself only
half-wired.

Both halves were closed in the same round, because they were the same gap.

#### What the storage service is told

The interesting decisions are not in the AES-GCM. They are in what leaks around
it, and three of them are refusals:

| withheld | why |
|---|---|
| the name | a file called `passport.png` says most of what the encryption was for. What goes up is sixteen random bytes |
| the type | `application/octet-stream`, which is not a polite fiction: what is stored **is** opaque bytes |
| the extension | kept off for the same reason. The recipient does not need it — the message carries the address and their client reads the file |

What is **not** hidden is the size, near enough. Padding costs something and is
a decision this library should not take on a caller's behalf unasked; said out
loud rather than left for somebody to discover.

And one refusal in the other direction: **there is no overload of `Encrypt` that
takes a nonce.** AES-GCM forgives nothing about a repeated one under the same
key — two files encrypted with the same pair hand anybody holding both the
difference of their plaintexts, and, silently, the material to forge a tag the
receiving side will accept. An overload would be used to encrypt two versions of
the same picture, which is exactly the case that loses everything. Every file
gets a new key as well, because the key travels to whoever is sent the file.

#### The round that could not be arranged before

Against Prosody and ejabberd: the ciphertext goes up, and then it is fetched
back **twice**. Once with the plain address and no key, to show that what the
service is holding is not the plaintext — and once through the key.

The middle step is the one that would be easy to leave out, and a suite without
it passes just as happily when nothing was encrypted at all: the bytes go up,
the bytes come back, and only the step nobody checked was missing.

It is also the only lane in this repository where a file passes through a
foreign server that cannot read it. Everything else here the far side can see:
a message, a room, an archive entry.

#### And the limit, said plainly

**The encryption is against the storage, not against the conversation.** The key
travels in the URL fragment to whoever is being sent the file, so anybody who
can read the message can read the file — and if that message went in the
clear, so did the key. `aesgcm://` in a body looks like more than it is. What it
buys is that the host holding the bytes is not among the readers: no more, and
not nothing.

#### The round

| what | result |
|---|---|
| mutations | 10, **all struck down** — no survivors |
| RatatoskrTests | 1325 tests — 1322 passed, 3 skipped on Windows |
| conformance suite | 93 tests; 87 passed and 6 skipped here |
| new rounds | 3 unit, 2 against the oracle, 1 × 2 services, 2 against our own server |

*Correction to D120:* the note there calls the local ejabberd's
`AnInvitationReachesSomebodyWhoIsNotInTheRoom` a failure of this machine's
spool. The first half stands — it fails with every change stashed, and the
container answers 93 of 93 — but "deterministic" was wrong: it has since
passed a full local run. It is flaky here and green there, which is a weaker
claim than the one that was written down.

*Still not here:* the two clients. The console and the web app can recognise a
media link and neither can send one, encrypted or otherwise — the same shape
as D117 and D118, where the library got a thing and the clients caught up after.

---

### D122. A face ✅ — XEP-0084 over PEP, and a branch that was not there

The nodes have existed since the OMEMO work and the picture did not. What it
needed was not much code; what it found was four things, and three of them were
in the tests rather than in the protocol.

#### Two nodes, and the split is the design

The **metadata** node carries a few bytes saying what the picture is and is what
every subscriber is pushed; the **data** node carries the picture and is only
ever fetched, by id, by whoever does not have it. A person with three hundred
contacts and a new photograph therefore sends three hundred short notices and
not three hundred photographs.

Three decisions follow from that and none of them is arithmetic:

- **the picture goes up first.** Announce first and every subscriber asks for
  something that is not there yet; one that caches the miss shows nothing until
  the next change. And the announcement is not sent at all when the picture did
  not go.
- **an empty `<metadata/>` is how a face comes down.** A node left alone goes on
  announcing the old picture to everybody who subscribes later, so removal has
  to travel as something rather than as silence.
- **the bytes are checked against the id they were fetched under.** Not because
  that makes the picture trustworthy - the publisher controls both nodes and can
  publish whatever they like, consistently - but because the id is what
  everything downstream caches by. Bytes filed under an id they do not hash to
  are shown for every later avatar that really has it, long after the mistake
  has been fixed everywhere else.

#### Neither far side had personal eventing switched on

The first run of the lane answered `<service-unavailable/>` to every publish.
Prosody needs `mod_pep`; ejabberd needs `mod_pubsub` with the `pep` plugin **and
`mod_caps`**, which it refuses to start without.

That last dependency is the mechanism itself, stated by the server: it decides
whom to push a node to by reading the caps in their presence, so a pubsub service
with nowhere to keep caps has nobody to push to. Which is also why
`urn:xmpp:avatar:metadata+notify` had to go into our own feature list - without
it nothing here would ever learn that somebody changed their picture, and not
through an error but through silence.

**The fourth time in this suite**, after MUC, the archive and the upload service,
that a module was there all along and had to be asked for. The comment in
`ProsodyAvatarTests` originally said the opposite - that Prosody carried PEP as
part of pubsub and needed no line - which sounded like knowledge and was a guess.
It is corrected in place rather than quietly fixed.

#### Four mutations survived, and one of them was right to

| survivor | what it turned out to be |
|---|---|
| the size limit removed | **the round could not see it.** It announced a huge size for a small picture, so the *length* check refused the bytes either way |
| the namespace check removed | the same masking: the foreign-namespace element carried the wrong bytes, so the length check caught it first |
| the publish order reversed | **nothing observable afterwards says which went first** - both succeed. Asked of the test server instead, which wrote both stanzas down as they arrived |
| the removal branch removed | **there was no branch.** Both sides of it ended at an empty list, so an unreadable announcement already arrived as "this person has no picture" |

The last is the finding. The code said in a comment that it told a removal apart
from something it could not read, and did not: `IsNoAvatar(x) ? [] : InfosIn(x)`
gives an empty list either way. **A mutation that removes a distinction which is
not there cannot fail**, and that is what it looked like from the outside - a
survivor with no obvious test to write.

Three cases now, not two: a picture, a removal, and an announcement that says
nothing. The third raises no event, because "I could not read that" and "this
person has no picture" lead to opposite things on a screen.

#### The round

| what | result |
|---|---|
| mutations | 10, **all struck down** after the four above got the tests they needed |
| RatatoskrTests | 1336 tests — 1333 passed, 3 skipped on Windows |
| conformance suite | 99 tests; 93 passed and 6 skipped here |
| avatar lane | 3 rounds × 2 services |

*Also in this entry:* the first lane here that needs the two accounts to know
each other. Rooms, archives and uploads all work between strangers; a PEP push
does not, so the rounds establish the subscription for real - and the helper that
does it has to be idempotent, because these are real accounts whose rosters
outlive the suite. The first version waited for a request that only ever arrives
once, so it was green on the first run and hung ever after.

*And a second of the same kind:* a server sends the last item of a PEP node when
presence is exchanged, so the first announcement to arrive is whatever was
published in an earlier round. A round that took the first one with anything in
it reported the previous picture as this one — green, and wrong.

*Still not here:* the two clients. Neither the console nor the web app shows a
face, and neither can send a file. Three entries running now.

---

### D123. The clients catch up ✅ — files in both, a face in one, and an address that carried a key in the clear

Three entries running ended with the same sentence: the library can send a file
and carry a picture, and neither client could do either. This is that sentence
being deleted.

#### The console

`/send <path>`, and `/send -e <path>` for a file the storage host cannot read.
The announced limit is asked for **before the file is read from disk**, because
a refusal that arrives after a hundred megabytes have been read is a worse way
to learn it.

`/avatar` publishes a picture, `/avatar off` takes it down, `/avatar <jid>`
fetches somebody else's and says where it went. A terminal cannot show a face;
what it can do is say there is one and put it where something else can open it.

**A change announced by a contact is a note and not a fetch.** What arrives is a
few bytes saying what the picture is; fetching it unasked would let every contact
who changes their avatar decide that this machine downloads something.

And an incoming file message is shown as a file rather than as the address it
is. The body of such a message *is* the URL — which is right, and is what a
client that never heard of XEP-0066 needs — but this one has heard of it. The
aesgcm key stays off the screen: a terminal is copied, pasted into a bug report,
sent on.

*Also corrected:* a comment in `MediaLinks` saying Ratatoskr does not read the
OOB element. It has since D119. Where the element speaks it is believed over the
heuristic; the heuristic stays for the messages that carry none, which is most
of what is in the wild.

#### The web app, and the one rule worth writing down

A paperclip beside the composer, and behind it a rule that is one line long and
easy to get backwards: **the conversation's encryption decides the file's.**

Not "encrypt whenever OMEMO is available" — that encrypts files in a chat
somebody deliberately left in the clear. Not "never" — that puts a photograph on
a server in a conversation somebody deliberately encrypted. Somebody who turned
encryption on and then sent a photograph in the clear would be right to be
surprised, and nothing about a working upload would have told them.

Both directions are checked by looking at what is **on the server**, because an
assertion on the address alone passes for a client that wrote the scheme and
forgot the encryption.

#### And the third test found something

The web app's end-to-end fixture runs a server speaking `ws://` and `http://` —
`AccountSettings` offers no way to trust a self-signed certificate, and rightly
so, because a web app that could would be one that can be talked into it.

Over that server an encrypted send produced an `aesgcm://` address and then
**spent thirty seconds failing a TLS handshake against a server that speaks
none.**

`aesgcm://` is defined as an https address with the scheme swapped. One built
over plain http therefore names somewhere that does not answer — and, worse,
carries the key on a transport that shows it. `ToAesGcm` refuses a non-https
address now, and `UploadEncryptedAsync` reports that rather than throwing: the
caller asked to send a file, and "it could not be done" is an answer. The file
is up by then and nobody will be told where, which is the better of the two
outcomes.

**Found by a test and not by reading.** The specification says https and it was
read; what was not thought through is what happens when the address is not one.

#### The round

| what | result |
|---|---|
| RatatoskrTests | 1337 tests — 1334 passed, 3 skipped |
| XMPPConsole | 29 tests |
| XMPPWebApp | 131 tests — 126 passed, 5 skipped |
| conformance suite | 99, unchanged by this |

*Still not here:* avatars in the web app. The console shows what it can of one
and the page shows none at all, which needs a place to keep them and a change to
the conversation list rather than another command.

---

### D124. A face in the page ✅ — the fourth quadrant, and the one client that has to fetch

D123 ended by naming what it had not done: avatars in the web app, "needs
somewhere to keep a picture and a change to the conversation list rather than
another command". This is that, and both halves of that sentence turned out to
be the easy part.

#### The rule this client breaks on purpose

The console shows a note when a contact changes their picture and **fetches
nothing**, and D123 gave the reason: fetching unasked would let every contact
who changes their avatar decide that this machine downloads something.

This one fetches. Not because the reasoning changed but because the conclusion
does not follow for a page: a terminal cannot draw a face, so there the fetch
buys nothing at all and is pure cost, while a list of conversations without
faces is the feature not being there.

So what a contact gets for announcing is worth writing down exactly, because
that is the thing being traded:

- **one IQ round trip** to their own node, through our own server — not an
  address they chose. That is the whole difference from `MediaStore`, which has
  a page of rules about private addresses and redirects because there the URL
  comes out of a message;
- **only if they are in the roster.** Checked before the round trip, and again
  in `ChatStore.SetAvatar` before anything is shown;
- **only what will be shown.** The size, the type and "offered over HTTP
  instead" are read out of the announcement *first*, so a picture this will not
  serve costs nothing at all;
- **only if it is not already here.** The id is the SHA-1 of the bytes, so the
  common case — somebody comes online and announces the picture we have had for
  a month — is a dictionary lookup and a return.

#### One rule, three places, and why that is not duplication

The id is the hash of the content. Everything else follows from it:

| where | what it does with the id |
|---|---|
| the store | files by it, and refuses bytes that do not hash to it |
| the route | is keyed by it, and answers `immutable` for a year |
| the fetch | does not happen at all when it is already on the disk |

The library checks the hash too, in `FetchAvatarAsync`. It is checked again in
the store because that is the layer whose entire contract is *filed by the hash
of its content* — a store that trusts its caller's idea of the hash does not
have that contract. And the consequence of getting it wrong is not a missing
picture: bytes filed under an id they do not hash to are shown for **every later
avatar that really has that id**, by that browser, for a year, because the route
told it the address can never change.

#### The check `MediaStore` has no equivalent for

The type of an avatar is a string somebody in the roster typed into a stanza.
`MediaStore` gets its type from an HTTP server; this gets it from a contact. And
what lies at the other end of it is this program's own origin, where a stored
file a browser treats as a document is script running with this session.

`nosniff` is what actually stops that, and on any browser of the last decade it
is enough. The store checks the first bytes against the claimed type anyway:
four bytes of work, and a file that is not what it says it is has no business
being kept at all. `image/svg+xml` is not on the list — an SVG *is* a document
with scripts in it.

**Not decoding, though.** Nothing in this process parses these images. They are
stored as they arrived and handed to the browser, which is the one program in
this picture whose image decoders are sandboxed and updated weekly.

#### The round, and the two tests that were measuring nothing

Eleven mutations. The first pass caught nine.

**`any id is an id` survived.** The traversal round asked for
`../../../../windows/win.ini` and was satisfied by the refusal — but the refusal
would have come with the check deleted too, because there is no `win.ini.png`
anywhere. It was testing that a file does not exist. It now puts a real picture
where the traversal lands, one directory above the store, so the only thing
between the request and that file is the check.

**`no roster check` survived, and this one is the D122 species again:** the
test's own remark claimed it was measuring our side, and it was measuring the far
side's. A stranger's announcement never left the server, because who is pushed a
PEP event is decided by the *publisher's* roster — so nothing arrived, nothing
was fetched, and deleting our check could not change that. The stranger now has
a roster with us in it while ours has none of them, which is what a far server
keeping a one-sided subscription looks like from here. That the event now
arrives is not shown by the assertions, which assert that nothing happened: it
is shown by the mutation being caught.

| what | result |
|---|---|
| XMPPWebApp | 150 tests — 145 passed, 5 skipped (was 131) |
| mutations | 11, all caught |
| conformance suite | 99, unchanged by this |

*And the plumbing that was written and then deleted:* an `account` sub-event on
the stream, so that a second settings page open somewhere else would learn of a
new picture. Nothing listened to it — the account page does not use the store,
and the case is one reload away from fixing itself. A stream event with no
listener is not a feature, it is a thing to maintain.

---

### D125. One cannot encrypt to a nickname ✅ — OMEMO in a room, and the setting it needs first

Three stale lines in the README, then the thing they were about. The lines
first, because they were the kind of sentence D122 and D119 both got caught by:
one said moderating and inviting were not here (D117), one said the serving half
of XEP-0363 was not here (D120), and one gave "no MUC" as the reason there is no
group encryption — a reason that stopped being true in D116.

#### The sentence the whole entry follows from

**OMEMO encrypts to the devices of a bare address, and a room hands out
nicknames.** Everything below is a consequence.

**A room may be made to tell.** A service is semi-anonymous unless told
otherwise and gives real addresses to its moderators only, so a participant in
an ordinary room cannot encrypt to anybody at all. `muc#roomconfig_whois =
anyone` changes that — which meant implementing the part of the owner protocol
this library had skipped since D116, where the whole of it was a single empty
submit.

And the form is fetched, changed and sent back whole. **A configuration form is
a state and not a patch**, and the short way is wrong in a way nothing reports:
a submit carrying only `muc#roomconfig_whois` tells the service every other
field is now unset. The service answers `result`, because nothing about the
request was malformed, and the room quietly loses its password, its member list
and whether it persists.

**Half a room is not a room.** If one occupant's real address is unknown there
is a person present who cannot read what is written — so the message is refused
and the refusal names them. That is the opposite of the answer for a missing
*device*, where the send goes ahead and the device is reported, and the
difference is the whole reason it is worth writing down: a device is invisible
and a person standing in the room is not. Skipping a contact's fourth device
makes them unreachable on one machine; skipping an occupant makes a conversation
that visibly includes them exclude them, and tells neither side.

**The service says who is behind a nickname, and the envelope checks it.** This
is where encrypting in a room differs from encrypting to a person, and it is the
part worth being exact about. The mapping from `room@service/alice` to
`alice@example.org` comes from the room service and from nowhere else — so a
service that wanted to read along could put its own account behind a nickname.

What stops that is XEP-0420, which has been in this library since D62 and has
never had to carry anything: the sender writes their own real address *inside*
the encryption, and it is compared with the sender the stanza claims. A room
that lies produces a message that does not decrypt, rather than one that
decrypts as the wrong person. There is a round for exactly that, with the room
played by the test so it can be made to lie.

What it does **not** stop is a service adding an occupant nobody notices. In a
room the service decides who is in the conversation; encryption keeps the server
from reading along, it does not keep the room from inviting. Written down rather
than left implied.

#### What the far side corrected

Round 8 was written expecting that configuring a room mid-visit makes the
addresses appear. Prosody accepts the configuration, announces it with status
172 — and **does not send the occupants again**. Nothing in section 10.2.1 says
it must.

Two things came out of that. The first is ours: **the client did not read 172 at
all.** It arrives as a message carrying nothing but status codes, so a client
watching presences for what a room is never hears it, and ours went on believing
every configured room was still anonymous. The second is the far side's, and it
is not a fault to work around: whoever is already in the room stays nameless
until they send a presence of their own. Re-joining to force it would throw
everybody's view of the room away to fetch something the specification never
promised. The addresses arrive for whoever comes in **after** the configuration,
which is the order anybody setting up an encrypted room would use anyway — and
is now what the round checks.

*Also found, and left alone:* against a server that remembers, a client keeping
its OMEMO material in memory publishes a new device id every run, and the device
list in PEP is the account's. After a handful of runs it names devices whose
bundles nobody will ever publish again, and every one is reported skipped for
ever. The library is right to send anyway; the round was wrong to demand an
empty list, and now asks the narrower question — whether the device on the other
end of *this* conversation was left out.

#### The round

| what | result |
|---|---|
| RatatoskrTests | 1355 tests — 1352 passed, 3 skipped (was 1337) |
| mutations | 11, all caught on the first pass |
| conformance suite | 103 tests, 4 new — two rounds against each service |
| Prosody room lane | 15 of 15 |
| ejabberd room lane | 14 of 15; the one red is the invitation round, which is red on an untouched tree too |
| XMPPConsole | 29 tests |

The console can write encrypted in a room: `/roomencrypt` for the setting, and a
line then says which of the two it was — a lock, or the reason it went in the
clear. It asks before configuring, because that changes the room for everybody
in it.

*Not here:* the web app, which has no rooms at all — there is nothing to encrypt
in yet. And the ejabberd invitation round, still flaky, still older than this.

---

### D126. A room is not a conversation ✅ — the web app gets a view of its own

D125 ended by saying the web app has no rooms, so there is nothing to encrypt
in there. This is the rooms, in a separate view — which is what was asked for
and, as it turns out, the only shape that works.

#### Why separate is not a preference

The two look identical: a list on the left, lines in the middle, a box at the
bottom. Underneath, **four rules differ, and every one of them is the kind that
produces a plausible screen and a wrong one**:

| | a conversation | a room |
|---|---|---|
| who is at the far end | one person, whose presence is a field | a list of people who come and go |
| what they are called | a contact in the roster | a nickname that stops existing when they leave |
| a delivery receipt | a tick | twenty stanzas everybody present sees |
| what decides encryption | whether the far end has a device that can read it | whether the *room* names its occupants (D125) |

Merging them means carrying four sets of rules in one object and a flag saying
which apply. So: a store of its own, routes of their own under `/rooms`,
sub-events of their own on the stream, and a page of its own with a third
column for the occupants — which a conversation has no use for and a room
cannot do without, because that column is where one sees whether the room will
say who anybody is.

This is the same split Ratatoskr made in D116 for the same reason, one layer up.

#### The line this replaces

```csharp
// A room is not a conversation this client knows how to hold.
if (Message.Type is MessageType.GroupChat) return;
```

Every room message this app ever received went on that floor.

#### Three decisions worth writing down

**Nothing is archived.** The conversations are written to disk and the rooms are
not — a room keeps its own history on the server (XEP-0313), which is the one
place it belongs, because somebody joining later gets it from there too. Leaving
a room therefore takes its lines with it, and that is not a loss: what was said
is where it always was.

**The occupant list is replaced, never patched.** Occupant events arrive as
"joined", "changed", "left" and could be applied one by one; then a missed event
leaves somebody in the list for ever. In an encrypted room that is not cosmetic
— the count of who can read this would be wrong. The library holds the list
correctly anyway, so it is copied whole.

**Our own line goes in on sending, not on the reflection coming back.** A
service hands every message to everybody including the sender, so waiting for it
would look tidier. It cannot be done for an encrypted room: an OMEMO element
carries no key for the device that made it, so our own line comes back as one we
cannot read. One path for both, and the reflection is recognised by its id and
dropped — without which every room shows everything twice.

#### The round, and the flake it turned up

Twelve mutations, all caught on the first pass — and then the full suite went
red once in three on a test that had nothing to do with rooms.

`AFileGoesUpAndTheConversationSaysWhere`, from D123, waits for the connection
and then sends a file, expecting the plain path. But the rule that lane exists
for is that **the conversation decides**, and the round never said what the
conversation was: when OMEMO switched on between the sign-in and the send, the
file took the encrypted path, which over that plaintext test server is the
refusal the round below it pins. It has been latent since D123 and showed now
because this entry added enough fixtures to shift the timing.

It turns encryption off for that conversation now, which is what a round about
the plain path has to say out loud. Four full runs green afterwards.

| what | result |
|---|---|
| XMPPWebApp | 166 tests — 161 passed, 5 skipped (was 150) |
| frontend | 38 tests (was 30), typecheck clean |
| mutations | 12 on the server, 3 on the front end, all caught |
| Ratatoskr, conformance | untouched by this |

*The front end is tested in two ways because only one of them can be imported.*
The text helpers have no runtime imports, the way `chat/links.ts` has none, so
node runs them. The markup builders import `html.ts` and cannot be loaded that
way — and what matters about them is not what they draw but that **everything on
this page is chosen by somebody else**: a nickname by whoever walked in, a
subject by whoever set it, a refusal by the service. `html` escapes every
interpolated value and the only ways past it are `raw()` and `innerHTML`, so
those two are checked in the source, which needs no DOM and is exactly the
invariant the file header claims.

---

### D127. A lock that nobody else could open ✅ — what running it found that no test asked

D126 shipped a room view that had never been opened in a browser, and said so.
This is what opening it found. Three things were the front end. The fourth was
the protocol, and it is the reason this entry exists.

#### A moderator could encrypt into a room where nobody could read it

A semi-anonymous room gives real addresses **to its moderators**. So a
moderator's own recipient list is complete — and that was the whole of what
`OmemoRooms.WhyNot` asked: *can we name everybody*. It answered null, the lock
closed, and the encryption worked, in the one direction that does not matter.

Everybody else in that room sees nicknames. When the message arrived they could
not say who sent it, could not find the session, and read nothing at all.

**Nobody was told.** The sender saw a lock, the room saw silence. That is, word
for word, the failure the file was written to refuse:

> Silently excluding somebody who is standing in the room is worse than not
> sending: the room looks whole to everybody in it, and the person who cannot
> read is not told, and neither is the sender.

It arrived through the one door left open. The question had to be *does this
room name everybody*, and it is asked now before the recipient list rather than
after it.

#### Why nothing caught it

Eleven mutations in D125, twelve in D126, two conformance rounds against each
service, and all of them green — because **every one of them configures the room
before anybody talks**. Nobody ever stood in the case where one side can see
what the other cannot, which is the case a real semi-anonymous room is in by
default and which every ordinary room starts as.

The far-side lane was not enough either, and that is worth naming, because the
whole suite rests on the argument that a foreign server asks questions we would
not. It does — but only the questions the round puts to it. Round 9 says "make
the room non-anonymous, then talk", so it measured the path somebody sets up
deliberately, and not the one somebody falls into.

What found it was two accounts, a real Prosody and a browser: Alice sent
`encrypted: true` and Bob's page showed the two older plaintext lines and
nothing else.

#### The three in the front end

| | |
|---|---|
| An element told to hide itself stayed on screen | the browser's `[hidden]` rule is `display: none`, and every rule in the stylesheet that sets a display beats it. The composer was offered where there was nothing to send to. Fixed globally: the next `hidden` would have had the same problem and nothing would have said so |
| The composer was offered for a room this app is not in | reachable by a bookmark to a room that was left. It asks the room's state now, not whether a JID stands in the URL |
| The answer to "make this room encryptable" claimed a state it could not know | the service announces the change in a message of its own, which arrives *after* the configuration is acknowledged — so the snapshot said "still semi-anonymous" while the change had taken. The banner comes from the event stream and is the truth; the toast says what was asked for |

#### What was looked at, and what it cost

The web app cannot be told to trust a self-signed certificate, and rightly so
(D123) — so Prosody's **test** instance got a plaintext WebSocket port for the
duration, which took two attempts: appended at the end of the config the
settings parse, load and silently do nothing, because in Prosody's config
language everything after a `VirtualHost` belongs to that host. The generated
file warns about exactly that trap in its own comments, about a different
setting. Put back afterwards; nothing plaintext is left standing.

*Also corrected in passing:* the Enter key in the composer looked broken and was
not. The browser automation was not delivering the key to the focused element; a
synthetic `keydown` sent the line. Worth writing down because the first reading
was "my handler is not attached", and acting on that would have been a change
to working code.

| what | result |
|---|---|
| RatatoskrTests | 1356 tests — 1353 passed, 3 skipped |
| XMPPWebApp | 166 tests, 38 on the front end |
| room lanes | 29 of 30; the one red is the ejabberd invitation round, older than all of this |
| the mutation | deleting the new guard takes three rounds down |

---

---

### D128. Connected is not visible ✅ — the flake that had been named six times

`AnInvitationReachesSomebodyWhoIsNotInTheRoom` has been written down as *not
from this change* in D120, D121, D123, D125, D126 and D127. D120 blamed this
machine's ejabberd spool; D121 corrected the word "deterministic" and left the
cause standing. It was neither. It is a race the round has always had, and two
of the three far sides are forgiving enough to hide it.

#### What the round actually did

```
27.182150  bob   -> <a h='2'/>                     bob's connect is finishing
27.183557  alice -> <message><invite to='bob'...   1.4 ms later
27.185620  ejabberd: bounce_offline_message        bob is not available - gone
27.223312  bob   -> <presence/>                    40 ms too late
```

`ConnectAsync` returns when the initial presence has been **written**. Traced on
the client side, bob's presence leaves at 318.80 ms, `ConnectAsync` returns at
318.81, and alice's invitation goes out at 318.87 - **70 microseconds later, on
a different TCP connection**. Which of the two reaches the server first is not
anybody's to decide. On this machine bob's presence loses by about 40 ms often
enough to be called flaky, and the number is the same both times it was
measured, which is what a delayed acknowledgement over the Windows-to-WSL
loopback looks like.

#### Why only one service ever said so

A message addressed to a bare JID with no available resource is a case the
specification leaves to the service, and the two answer differently. Put to them
deliberately, with the invitee not connected at all:

| | a message for somebody not yet available |
|---|---|
| **ejabberd** | `ejabberd_sm:bounce_offline_message/1` - **gone.** There is no `mod_offline` in this configuration |
| **Prosody** | kept and handed over when the account turns up |
| **our own server** | kept - `StoreOfflineMessages` defaults to `true` |

Both are allowed. That is the whole point: **two of the three far sides are
forgiving, so the round was green wherever it was forgiven** - locally against
Prosody, and in the nightly, where the timing on a Linux loopback rarely lets
the presence lose. The one strict counterpart was answering the question
honestly all along and was told it had a broken spool.

#### The fix, and where it lives

In `AForeignPeerTests.ConnectAsync`, which is the one door every far-side round
goes through - not in the invitation round, because the invitation round is not
special. A round trip after the connect settles it: RFC 6120, section 10.1 has a
server handle one stream's stanzas in order, so an answer to something sent
after the presence is proof that the presence is done with.

It is **asserted**, not awaited and forgotten. A service that does not answer
leaves the race standing, and a round standing in a race shall say so where the
race is rather than fail somewhere else every third run.

#### What it measured

| what | result |
|---|---|
| the round, before, alone | **8 of 8 red** - it was never flaky by itself, only inside a full run |
| the round, after | **10 of 10 green** |
| the mutation | the eight red runs *are* the mutation: same machine, same server, same binary, one line apart |
| conformance suite | **103 of 103** - 97 passed, 6 skipped, and for the first time nothing red |

*Correcting D120 and D121:* the spool was never involved. D120's own remark -
"a red test nobody explains is one the next person has to explain again" - held
for six entries, and the explaining cost more than the finding.

*Not changed on purpose:* ejabberd keeps running without `mod_offline`. It is
the only counterpart here that refuses to soften a race, which makes it the only
one that can find the next one.

---

### D129. What every round quietly arranged ✅ — the D127 shape, looked for on purpose

D127 and D128 are the same sentence twice: *a round that does not set up the
state it means to measure is measuring somebody's default.* Twice is a habit,
so this entry went looking for it rather than waiting to be bitten by it a third
time. One question per lane: **what does every round here arrange that a real
deployment does not have?**

#### The audit

| lane | what every round arranges | in the default state? |
|---|---|---|
| **rooms** | the room is ours, unlocked, non-anonymous where it matters, and **archiving is on for every room both set-ups make** | **no — two gaps, both real** |
| **avatars** | a mutual subscription and presence on both sides | **no —** a stranger's view is never taken |
| upload | nothing beyond discovery | yes |
| stream management | that the stream is managed | yes - that *is* the subject |
| federation | that the two hosts talk s2s | yes - that *is* the subject |
| availability, everywhere | that the far side has noticed a client | no, until D128 |

The three clean lanes are clean for one reason and it is worth writing down:
**the shape bites where the arrangement is a precondition, not where it is the
subject.** Negotiating stream management in the stream-management lane hides
nothing. Switching a room's archive on so that round 4 has something to measure
hides the room that has none.

#### Finding one: every round had the owner do the inviting

`AnInvitationReachesSomebodyWhoIsNotInTheRoom` and its nine neighbours invite as
the room's **owner** - the one person for whom it can never fail. Asked as an
ordinary occupant, the two services part company, and both are within section
7.8.1, which leaves it to the room:

| | a member asks somebody in |
|---|---|
| **ejabberd** | refused. The default room carries `muc#roomconfig_allowinvites` at **0** |
| **Prosody** | passed on |

**And the refusal reached nobody.** It came back as an ordinary message error,
`OnStanzaError` reported it as "a stanza to `room@service` was refused", nothing
could tell it from a refused message, `XMPPConsole` did not listen for those at
all - and `InviteToRoomAsync` had already answered **true**. *The sender saw
success and the room saw silence*, which is D127's sentence word for word, one
lane over.

Fixed where the name of the person still exists: the error carries the stanza
that provoked it, so `MultiUserChat.RefusedInvitation` reads the `<invite to=/>`
out of it and `OnInvitationRefused` says who was never asked. Beside the general
event rather than instead of it - whoever listens for refused stanzas keeps
hearing about this one. The console prints a warning now. And
`InviteToRoomAsync` says in its own documentation what `true` means, because
that is where the next caller will look.

#### Finding two: a room without an archive, and the README was half right

Both set-ups switch archiving on for **every** room they create - done in D116
for a good reason, since without it round 4 has nothing to measure - so the
state a room is in when nobody has arranged anything had never been entered
here. What the README said about it came from one observation of Prosody made
while chasing something else, and **ejabberd had never been asked**:

| | a message in a room that does not archive |
|---|---|
| **Prosody** | no name of its own. Nothing in that room can be answered |
| **ejabberd** | named anyway. Replies work there |

So "a room without an archive is one in which nothing can be answered" is
Prosody's behaviour and not a rule, and the README says so now. What the round
checks is therefore **ours** and not theirs: that a reply points at the room's
name or at nothing, and never at the sender's own id - which is XEP-0461
section 4 and holds either way.

*Also learned on the way, and a client needs it:* **the field has two names.**
Prosody calls it `muc#roomconfig_enablearchiving`, ejabberd plain `mam`, with no
`muc#roomconfig_` in front. One that knows a single name configures nothing at
all on the other service, and is told so only because `ConfigWith` reports what
a form does not have (D125) instead of inventing it.

#### What the mutations say, and what is peculiar about them

| mutation | result |
|---|---|
| the refusal is no longer recognised | **ejabberd red, Prosody green** |
| `ReplyToAsync` answers a message the room never named (the D114 defect back) | **Prosody red, ejabberd green** |

Mirror images, and that is the argument for two counterparts stated more
sharply than before: **neither round is load-bearing against both.** Each is
pinned by whichever service is the strict one *there*, and which one that is
changes from question to question. A suite with one far side would have caught
one of these two and called the other one green.

#### Still not measured, and why — *closed in D131*

**A stranger's view of an avatar.** `TwoContactsAsync` subscribes the two
accounts to each other, and their rosters outlive the suite, the machine and the
test order - so a round that unsubscribed them would be the flake D128 just
finished removing. It needs a **third account that nobody ever subscribes to**,
which is a change to both set-up scripts and the container. The same account
would carry the member-invite round to a real third party instead of to somebody
already in the room, and the affiliation-list work.

#### What it measured

| what | result |
|---|---|
| conformance suite | **107 of 107** - 101 passed, 6 skipped here, nothing red |
| RatatoskrTests | 1359 - 1356 passed, 3 skipped; 1356 before |
| new rounds | 2 × 2 services |
| new unit rounds | 3, including both directions of "an invitation is not its own refusal" |

---

### D130. The rest of the owner protocol ✅ — taking a room down, and who is on its lists

What XEP-0045 had left here since D117 was the owner's half beyond configuring:
**section 10.9**, destroying a room, and **section 9.5**, the affiliation lists.
D125 had already taken the one configuration setting that OMEMO depends on; this
finishes the rest of it.

#### A destroyed room is not a left room, and it looks exactly like one

This is the whole of it. Section 10.9 gives the destruction **no status code of
its own**: what arrives is an ordinary unavailable presence for one's own
nickname, and the only thing that separates it from walking out of the room is a
`<destroy/>` inside the wrapper. So a client reading the numbers instead of the
elements tells somebody they have left a room they never left.

And it throws away the one part of a destruction that is of any use to anybody:

| | |
|---|---|
| **without an alternative** | everybody is left nowhere |
| **with one** | the room moved, and where to is in the stanza |

A client that drops the address has silently turned the second into the first.
It travels through the service and cannot be arranged from this side, which is
why the conformance round asks for it and the unit round cannot.

The recognition sits **before** the nickname-change branch and before the
departure branch, and both orderings matter: a destruction has no nickname to
change to, and the departure branch would otherwise claim it. The unit round
checks that `OnRoomLeft` does *not* also fire - whoever listens for both would
be told twice and the second telling is false.

#### The lists, and why a `result` was never enough

Setting an affiliation is an IQ that answers `result`, and **a `result` says the
service accepted the request, not that anybody is on any list.** Since D117 this
suite has been reading affiliations back out of the *presence* the room sends,
which works only while the person is standing in the room - and an affiliation
outliving the visit is the entire difference between it and a role. That was the
one part never checked against the thing that keeps it.

Two decisions in the reading:

- **null and empty are different answers.** null is "the room would not say",
  which it says to anybody not entitled to ask; empty is "nobody". A caller that
  folds them together reports an empty member list for a room it simply may not
  administer.
- **An entry with no real address is dropped.** An item carrying only a nickname
  names somebody standing in the room at this moment and says nothing about who
  is on the list. Carried through, it would put a name in front of a caller that
  cannot be promoted, banned or taken off again.

*And one that is easy to get wrong invisibly:* a destruction goes in the
**owner** namespace and an affiliation list in the **admin** one. The element
names are identical in both, so the mistake does not look like one - it just
gets refused by every service. There is a round for it.

#### And the fix broke something that was working by accident

The web app removes a room’s row when it hears `OnRoomLeft`. Until this entry a
destruction **was** an `OnRoomLeft`, because the library could not tell the two
apart - so the row disappeared, correctly, for a reason nobody had chosen. The
moment the library learned the difference, the web app stopped hearing about it
at all: a room taken down would have stayed in the list for ever, with somebody
typing into it and the address everybody was sent to going nowhere.

Caught by looking rather than by a test, which is the point: **a thing that
works for the wrong reason breaks the moment the reason is corrected, and
nothing says so.** There is a round for it now, and the mutation - not removing
the row - takes it down.

#### What it measured

| what | result |
|---|---|
| conformance suite | **113 of 113** - 107 passed, 6 skipped here |
| RatatoskrTests | 1363 - 1360 passed, 3 skipped; 1359 before |
| XMPPWebApp | 167 - 162 passed, 5 skipped; 166 before |
| new rounds | 3 × 2 services: the destruction seen by somebody else, a room that is not everybody's to take down, and the lists read back |
| new unit rounds | 4, including both directions of destroy-against-depart, and one in the web app |

| mutation | result |
|---|---|
| a destruction is read as a departure | **both services red** |
| the alternative is dropped on the way in | **both services red** |
| the list comes back empty | **both services red** |
| the web app does not remove the destroyed room | **red** |

Unlike D129's pair, these three go red everywhere, and the reason is worth
naming: nothing here is a service's choice. Both counterparts destroy a room the
same way and keep the same lists, because section 10.9 and section 9.5 leave
them nothing to decide. Where the specification is definite, one far side would
have done.

#### Still not here — *all three done in D133*

Voice requests (section 8.6), registering a nickname with a room, and entering
one that wants a password. None of them is load-bearing for anything else in
this project, which is why they are named rather than done.

---

### D131. A third account ✅ — a stranger, and what one is for

D129's audit ended with one gap it could not close: **a stranger's view of an
avatar**. Alice and Bob subscribe to each other for the avatar lane, and a roster
on a real server outlives the test, the suite and the machine - so unsubscribing
them would have been the order-dependent flake D128 was spent removing. The
question needed somebody nobody had ever asked for anything.

`carol` is that account. Both `setup.sh` scripts register her, the nightly runs
both scripts, and the note beside her name in each says the one thing about her
that matters: **nothing may ever subscribe her to anybody.**

#### What she bought, and the one that found something

| round | what only a third account can ask |
|---|---|
| **a stranger is not told** | one publish, watched at the same moment by a contact and by a stranger |
| **a member invites an outsider** | D129's round invited somebody already in the room, because there was nobody else |
| **a member list is the door** | one person on the list gets in, one not on it does not |

#### Both services hand somebody's face to a stranger who asks

The push is withheld, correctly, by both. Carol connects the way Bob does, sends
the same presence carrying the same caps, and differs from him in exactly one
thing - and the announcement that reaches him does not reach her.

Then she asks outright, and **both services give it to her.**

> XEP-0163 section 5: *a PEP service MUST support the 'presence' access model
> and set it to the default.* Under that model (XEP-0060, section 4.5) retrieval
> wants a subscription of `from` or `both`. Carol has neither.

What could **not** be established from here: whether the node was created with an
open model in D122 and has kept it, or whether the model is never consulted on
retrieval. Neither service would answer a configuration query for its own PEP
node, so the two cannot be told apart from this side.

So it is **pinned as the measured fact it is** rather than asserted as a rule.
Two independent implementations agreeing against one's reading of a
specification is a reason to write down what they do, not to go red for ever:
the round asserts the current behaviour, says in its own failure message that a
red here means a service became stricter, and tells whoever finds it to turn the
round round. A finding that only prints is one nobody reads.

*The silence is measured and not assumed*, which is the part that makes the
round worth anything. A round that only waited for Carol to hear nothing would
pass just as happily against a server that had published nothing at all - the
D101 failure, a run that measured nothing looking like one that measured
everything. Here the same stanza reached Bob while Carol's silence was being
waited for.

#### What it measured

| what | result |
|---|---|
| conformance suite | **117 of 117** - 111 passed, 6 skipped here |
| new rounds | 2 × 2 services, and round 14 rewritten to invite a real outsider |

| mutation | result |
|---|---|
| the silence is asked of the contact instead of the stranger | **both red** |
| nobody is put on the member list | **both red** - and the refusal is the room's own words |
| the room never becomes members-only | **both red** |

#### Still not done with her — *both done in D132*

Carol is a stranger to the *other two accounts*, not to the services. What she
could still ask: whether a room's archive is readable by somebody who was never
in it, and what an upload slot issued to one account is worth to another. Both
are the same shape as the avatar question - an authorisation that only shows
itself when the asker has no standing - and neither has been put to a far side
here.

---

### D132. Two authorisations that only show themselves to somebody with no standing ✅

The two questions D131 left open, and they turned out to be different in kind:
one is a rule both services keep and nobody had checked, the other is a rule
that says the opposite of what one expects.

#### The archive: the test is the right to enter, not the memory of having been

The expected finding was a leak. It is not one. XEP-0313's business rules:

> A MUC archive MUST check that the user requesting the archive has the right to
> **enter** it at the time of the query and only allow access if so.

and for the open case, spelt out: an open room's archive *can generally be
accessed by any users (including those who have never entered the room) who do
not have an affiliation of 'outcast'*.

So a stranger reading a public room's log is the specification, and both
services are right to hand it over. *(Read more into the XEP than it says: it allows this and
requires nothing of it. Prosody stopped doing it on 1 December 2026 - D145.)* **Worth measuring before writing down**,
because the opposite is what one assumes - and the round would have been written
backwards, which is exactly what happened to round 8 in D127.

What makes it a round rather than an observation is the second half. *At the
time of the query* is a requirement no single query can test: a service that
decided once, when the room was made, answers the first question
indistinguishably. So the round asks twice - same archive, same asker, same
query - with one thing changed in between: **she may no longer enter.**

Both services shut it. The mutation, leaving the ban out, takes both down.

#### The upload: the address is the whole of the protection, and that is the design

The lane has been putting files up and fetching them back since D119 and had
never once asked who is allowed to. The answer is nobody in particular:

> Anyone who knows the URL SHOULD be able to access it.

A file is guarded by its address and by nothing else, and that address travels
in a message through servers this project does not own. **That is the entire
argument for XEP-0454**, implemented in D69 and completed in D121, and it had
been living in remarks rather than in a round. It has one now: a client with no
stream, no account and no standing of any kind fetches the bytes and gets them.

Not the third account, which would be too much standing - carol has accounts on
these servers. A passer-by with a URL has nothing.

*And beside it, pinned rather than required:* **neither service lets a slot be
filled twice** - ejabberd answers 403, Prosody 409. XEP-0363 is silent on the
point, so this is what they do and not what they must, and it is worth having
written down because the alternative is grim: a PUT URL and a GET URL that
differ only in the verb would let anybody who was sent a file quietly put
something else in its place, under the address the recipient already trusts.

The round checks the bytes afterwards as well, which a status code does not
prove: a refusal that had already written the file would look identical from
outside.

#### What it measured

| what | result |
|---|---|
| conformance suite | **121 of 121** - 115 passed, 6 skipped here |
| new rounds | 2 × 2 services |

| mutation | result |
|---|---|
| the ban is left out | **both red** - the archive goes on answering |
| nothing is uploaded before the second PUT | **both red**, at the fetch: 404 on ejabberd, 410 on Prosody |
| the second PUT goes to a *fresh* slot | **both red** - 201, which is what isolates "already filled" from "refuses hand-made PUTs" |

#### What the two have in common

Both are authorisations that are invisible from inside. Alice cannot discover
either of them: she may read the archive because she is in the room, and she can
fetch her own upload because she has the address. Neither says anything about
what is being checked. It took an account with no standing to find out that in
one case the answer is checked continuously, and in the other there is no answer
because there is no question.

---

### D133. What XEP-0045 had left ✅ — a password, a voice, and a name held

The three D130 named and left: entering a room that wants a password, asking to
be allowed to speak, and holding a nickname. They turned out to be three
different kinds of unfinished.

#### The password: built, never met

The client half has existed since **D116**. The `<password/>` goes into the join
presence, `JoinRoomAsync` has taken one all along, and no round had ever stood in
front of a room that wanted one. So what was missing was not code - it was the
only thing that makes the code mean anything: a service reading it, and refusing
without it.

Both halves are asked together, because either alone passes for the wrong
reason. A room that let everybody in passes the second; a room nobody can enter
passes the first.

*And the field has two names again.* Prosody's configuration form offers
`muc#roomconfig_roomsecret` and nothing else; ejabberd offers a
`muc#roomconfig_passwordprotectedroom` switch beside it. **Third time in five
entries** that a setting is named differently by the two services - after the
archiving field (D129) and the invite permission (D129). A client that knows one
name configures nothing at all on the other.

#### The voice request: nothing marks it

This is the one worth the entry. A voice request (section 8.6) arrives as an
**ordinary message with no body and no status code** - only a data form inside
it. So:

> a client reading bodies shows nothing, a client reading status codes sees
> nothing, and the person standing in the room goes on waiting to be let speak
> while every moderator is told and none of them knows it.

That is, exactly, the shape of the configuration notice D125 found, and it had
been missed for the same reason. The console prints it now, with the real
address beside the nickname where the room gave one - in a semi-anonymous room
that is the whole of what a moderator has to decide on.

The answer goes back as the **whole form**, the D125 rule again. Here nothing is
stored, so an incomplete answer resets nothing; what it does instead is name
nobody, and a room matches an answer to a request by what is in it.

And the round asserts not that the answer was *sent* but that it **did
something**: a service that took it politely and left the role alone would pass
everything up to that point. The mutation - answering `false` - takes it down on
both.

#### The nickname: it was under somebody else's name

Nothing in this library looked like section 7.10 because it is **XEP-0077
pointed at a room**: `jabber:iq:register`, not any namespace of XEP-0045's own.
It had been searched for under the wrong name.

A reservation is not an affiliation, and the difference is worth keeping
straight: being on the member list says one may enter, holding a nickname says
nobody else may enter under that name. Different protocols, different places,
and D130 did the first without touching the second.

**The two services answer the read-back differently.** Both say the reservation
exists; ejabberd names it, Prosody does not. Neither is wrong - the section has
the service return the registration form and does not oblige it to fill anything
in - so `MucNicknameRegistration` keeps *is there one* and *what is it* apart. A
client that read only the name would report no reservation against Prosody where
there is one. That is the same D130 lesson about null and empty, one protocol
over.

#### What it measured

| what | result |
|---|---|
| conformance suite | **127 of 127** - 121 passed, 6 skipped here |
| RatatoskrTests | 1367 - 1364 passed, 3 skipped; 1363 before |
| new rounds | 3 × 2 services |
| new unit rounds | 4, including both directions of request-against-answer |

| mutation | result |
|---|---|
| no password is set on the room | **both red** |
| the moderator answers no | **both red** - the role never changes |
| the reservation is never sent | **both red** - and the message is D130's, about a `result` proving nothing |

#### Still not here

A private message to one occupant (section 7.5) and asking the service to invent
a room name (section 10.1.4). Neither is load-bearing for anything else here,
and the first is the more interesting of the two: it is a `chat` addressed to an
occupant, so what it costs is not the sending but deciding what conversation it
belongs to on arrival.

---

### D134. A word to one occupant ✅ — and the table that had been right by accident

XEP-0045 section 7.5, the last of the leftovers worth doing. The far side got it
right on both counts. What it found was here.

#### Why it needed the third account

Privacy is a statement about **who did not get something**, and with two
accounts there is nobody left over to be that person. Every other round in this
lane works with two: somebody sends, somebody receives. This one cannot, which
is why it could not have been written before D131.

So the round is three people in one room, and it is about the third.

*And the silence is measured, not assumed.* Alice says something to the room
first and waits for it to reach Carol; only then does the private word go to
Bob. A round in which Carol simply hears nothing would pass just as happily
against a room that delivers nothing to her - the D101 failure, twice avoided
now.

#### Asked twice, because delivery is not the only way out

The second round is the one that would be easy to leave out. A service can route
correctly and still write the line into the room's archive - it is a different
module that does the writing - and D132 established that **a room's archive is
open to anybody who may enter**. A private message in it is a private message
handed to every stranger who asks, a week later, with nobody present to notice.

Neither service does either wrong.

#### What it found here: a key that had been right for eighteen entries

A private message is addressed to `room@service/nick`. The last-sent table,
which XEP-0308 corrections are looked up in, was keyed by **bare** address - and
the bare address of an occupant is the room.

> So every occupant of one room shared one entry, and the correction that
> followed two private messages carried the id of the one sent to somebody else.

Section 5 of XEP-0308 has a correction replace a message from the same sender to
the same recipient. That one is for neither: the person receiving it has never
seen what it claims to replace, and what it does replace for them is whatever
else they were last sent.

The table was not wrong before. Bare-keying is *right* for an ordinary
conversation - somebody answering from their telephone is the same person - and
nothing had ever been addressed to an occupant, so the case did not exist. **It
had been correct for a reason that stopped holding the moment this entry added
the first caller that breaks it**, which is the D130 lesson turned around: there,
a correction broke something that worked by accident; here, a new feature did.

#### What arrives, and why the marker is not read

Section 7.5 asks a sender to add an empty `<x/>` in the `muc#user` namespace and
then says, in the same breath:

> because this requirement was only added in revision 1.28 of this XEP,
> receiving entities MUST NOT rely on the existence of the `<x/>` element on
> private messages for proper processing.

So it is **sent and never trusted**. The reading is done from the room table,
which is the only thing that can tell `room@service/nick` from a contact's full
address by looking at it - which is to say, it cannot be told by looking at it.

#### And the web app was relying on the two being the same

D130’s rule, applied on purpose this time: **whenever a distinction is
introduced, go and look for everybody who was relying on the two being the
same.** The web app filed an arriving private word as a chat, which opened a
conversation keyed by the room - and the conversation key is the address an
answer is sent to.

*The first fix was a no-op and the round caught it.* Filing it under the
occupant address changes nothing, because `ChatStore.AddIncoming` bares every
key it is given - correctly, since a contact is one conversation whatever device
they answer from. The round went red against the fix, which is what a round is
for.

It belongs to the **room**, because that is where it was said. It is a line in
the room now, and **marked** - which is not decoration: the composer under that
conversation answers the room. This app can read a private word and cannot yet
send one, and an unmarked line would be a trap of exactly the D127 kind.

#### What it measured

| what | result |
|---|---|
| conformance suite | **131 of 131** - 125 passed, 6 skipped here |
| RatatoskrTests | 1369 - 1366 passed, 3 skipped; 1367 before |
| XMPPWebApp | 168 - 163 passed, 5 skipped; 167 before |
| new rounds | 2 × 2 services, three occupants each |
| new wiring rounds | 2, and one in the web app |

| mutation | result |
|---|---|
| the recognition is switched off | **both red** - it arrives looking like a chat with a contact |
| the private word goes to the room's bare address | **both red**, by timing out: on both services a `chat` addressed there reaches *nobody at all* |
| the correction key goes back to the bare address | **red**, and the failure prints the correction with Bob's message id in it, addressed to Alice |
| the private word goes back into the chat list | **red** - it never reaches the room |

#### Still not here

Asking the service to invent a room name (section 10.1.4). It is the last of
XEP-0045 that is not here, and it buys nothing this project needs: the suite
makes room names out of GUIDs, which is the same unguessability by a shorter
route.

---

### D135. XEP-0308 where it was half done ✅ — in a room, and in the web app

The question was what became of Last Message Correction, "especially in the two
clients". The survey was worse than expected: the library could correct a
one-to-one message and nothing else, the web app could read a correction and not
send one, and in a room nobody could do either.

#### In a room it had never been possible

Two things stood in the way and each was enough on its own:

- `SendRoomMessageAsync` went straight to the connection, so **the table a
  correction is looked up in never heard of what was said in a room**;
- `CorrectLastMessageAsync` sent a `chat` — and a `chat` to a room's bare
  address reaches **nobody at all** on either service, measured twice now (D134,
  and again here as a mutation).

So the one case where a correction matters most - the wrong word standing in
front of forty people until it is replaced - was the one case that could not be
made. The fix is the D134 key again: a room's own line keys under the bare room,
a private word under the occupant, and the two cannot reach into each other.

#### The round is asked from the other occupant, and it had to be

**XEP-0308 does not say which id a correction in a room points at.** There are
two candidates and they behave differently: the sender's own, and the one the
room assigns (XEP-0359). The sender's own works *if* the service reflects it
unchanged to everybody - and that is invisible from the sending side, where the
id is whatever this client chose.

So the round watches Bob: the id he saw on the first line is the id the
correction names. Both services reflect it unchanged, which is what makes
corrections in their rooms work at all. Had one rewritten it, every correction
in its rooms would point at something nobody else can find.

*Three extensions, three answers to one problem:* XEP-0461 may **not** use the
stanza's id in a room (D114), XEP-0424 **must** use the room's, and XEP-0308
says nothing and is answered by measurement.

#### The web app could read a correction and not send one

Half an extension, and the half the person using it needs. It now corrects in
both views, by **up-arrow in an empty composer** - the line comes back to be said
properly, and sending it replaces rather than repeats.

**Refused where the conversation is encrypted**, and that is not timidity: a
correction carries the corrected text and this app can only send one in the
clear. Sending it would put on the wire, in plain, the very words that were
encrypted a moment ago - and it would look to whoever reads the result like a
successful correction of an encrypted line.

#### And the receiving rule, where it actually bites

> A correction MUST only be allowed when both the original message and
> correction originate from the same sender ... in MUCs and MUC-PMs the
> correction's full-JID must match the original full-JID.

In a one-to-one conversation the web app satisfied this by construction - the
conversation *is* the sender - which is why it had never needed saying. **In a
room it is not satisfied by anything**, and the room view had no correction
handling at all to get it wrong with. Adding the handling meant adding the rule
in the same breath: a correction may only replace a line from the same
occupant. Without it anybody standing in the room can rewrite anybody else's
words by naming their id, and the line keeps the name of the person who never
wrote it - worse than a forged message, because it is signed by somebody who is
there to be asked about it.

*Named rather than guessed at:* the nickname cannot catch somebody leaving and
another taking the name. Section 5 says a correction across a rejoin SHOULD be
refused, and in a semi-anonymous room there is nothing to tell the two apart
with.

#### What it measured

| what | result |
|---|---|
| conformance suite | **133 of 133** - 127 passed, 6 skipped here |
| RatatoskrTests | 1369, unchanged - what the library gained is measured against a real room service, not against itself |
| XMPPWebApp | 172 - 167 passed, 5 skipped; 168 before |

| mutation | result |
|---|---|
| a room message is not written down as correctable | **both red** - there is nothing to correct |
| the correction goes out as `chat` | **both red**, by timing out - it reaches nobody |
| the sender rule is dropped in the room store | **red** - Bob rewrites Alice's line and it keeps her name |

#### Still open

**XEP-0424 Message Retraction**, which is next and which this leaves in a good
position: the same id-keeping, the same same-sender rule, and one question more
that only a real service can answer - *the archiving service MUST store the
retraction message*, and what each of them does with the message it retracts is
theirs to decide.

---

### D136. Taking something back ✅ — XEP-0424, and a parser that measured itself

**Not a correction with an empty text.** XEP-0308 says *what I wrote was this
instead*; this says *forget that I wrote it*. The difference matters to whoever
is reading: a corrected line is still a line somebody said, a retracted one is a
claim that it should never have been there, and clients and archives are allowed
to treat them differently.

It no longer hangs on XEP-0422 - the dependency was dropped in version 0.4.0 -
so what goes on the wire is a plain `<retract/>` with two companions, one for
each kind of reader it has:

| element | for |
|---|---|
| `<retract/>` | a client that understands the extension |
| `<fallback/>` (XEP-0428) | one that does not, so it hides the sentence instead of showing it as something somebody typed |
| `<store/>` (XEP-0334) | the archive, because a message whose point is that there is nothing to read is exactly the kind a server drops |

#### One question, three extensions, and only this one answers it

> in group chats, the ID assigned to the stanza by the group chat itself must be
> used

XEP-0461 forbids the stanza's own id in a room and arrives at the same place
from the other direction (D114). XEP-0308 says nothing and was answered by
measuring two services (D135). **This one says it outright** - so
`RetractableId` is the same expression as `ReplyableId`, deliberately: they are
one question, and two expressions would answer it differently one day.

#### Asked twice, because delivery is not storage

Round 27 shows the retraction reaching the other occupant under the room's name.
Round 28 asks the thing no delivery can show:

> The archiving service therefore MUST store the retraction message, regardless
> of whether the original message is deleted or replaced with a tombstone.

That is the whole obligation, so the round asserts it and **reports** the rest.
And the two services differ:

| | keeps the retracted line in the room's archive |
|---|---|
| **ejabberd** | no |
| **Prosody** | **yes** |

Both are within the XEP. But with D132 in mind - a room's archive is open to
anybody who may enter - the second means a retracted line is still handed to
every reader who comes later, with the retraction beside it. The specification
allows it; a person taking something back would not expect it.

#### The round that measured this project and thought it was measuring a service

Round 28 was **red on both** on its first run, and the cause was mine.

`MessageArchive.Read` builds its own `XMPPMessage`, and that construction had
never been told about the two fields added to the record since it was written:
`InARoom` (D134) and `RetractsId` (this entry). So a retraction read out of an
archive came back looking like an ordinary message - and my assertion, with a
message about a MUST being violated, was measuring my own parser.

**Suspecting oneself first is the whole of what saved it.** Two independent
implementations agreeing against one's reading is a reason to look at the
reading; here the reading was a construction site nobody had updated.

The second half is worse than the first and would not have shown at all: without
`InARoom`, **a private message out of a personal archive reads as an ordinary
chat**, which is precisely the thing D134 was written to prevent. The live
branch had been taught and this one had not. It takes a predicate now, wired
from the room table.

*Third time for this shape:* D130 (the web app relying on two things being one),
D134 (the correction key right for a reason that stopped holding), and now a
record gaining a field and one of two constructors learning about it.

#### In the two clients

The console has `/unsay`, and it keeps what it needs to: **in a room the name to
retract under arrives only when the room hands our own line back**, so the entry
for a room is written by the reflection and not by the send. An arriving
retraction is written out as what it is, rather than as the fallback sentence it
carries - showing that would be this console pretending not to understand its
own extension.

The web app takes back from both views, by a **button** and not a keystroke -
explicit, because it cannot be undone. The line keeps its place and loses its
words: removing it outright would reshuffle a conversation under somebody who is
reading it and leave answers pointing at nothing, and keeping the words would
defeat the request.

And the same-sender rule again, where it bites: in a room a retraction may only
empty a line from the same occupant. Without it anybody standing there can take
anybody else's words away, and the line keeps the name of the person who did not
do it.

#### What it measured

| what | result |
|---|---|
| conformance suite | **137 of 137** - 131 passed, 6 skipped here |
| RatatoskrTests | 1372 - 1369 passed, 3 skipped; 1369 before |
| XMPPWebApp | 174 - 169 passed, 5 skipped; 172 before |
| new rounds | 2 × 2 services, 3 unit, 2 in the web app |

| mutation | result |
|---|---|
| the retraction sender rule is dropped | **red** - Bob empties Alice's line and it keeps her name |

*Also learned, and cheap to repeat:* `dotnet test --no-build` on the test project
after rebuilding only the app project gives a **false red** - the test project's
output holds its own copy of the app assembly. One minute spent on a failure that
was not there.

---

### D137. Four READMEs that had stopped describing their programs ✅ — and a list that rots in silence

The suite's own documentation looked current: `README.md` and this file both
moved with D136. That judgement covered the D136 additions and the counts, and
it did not survive the rest of this entry. The three libraries beside it had not
moved at all - Ratatoskr's README last before D128, the console's at D125, the
web app's at D126, which is nine, seven and six commits earlier.

Missing documentation is the ordinary half of that. The other half is worse.

#### A "not implemented" list is the part of a README that rots silently

Nothing ever fails when one goes stale. The feature list above it keeps growing,
the list below keeps naming the same absences, and the two drift apart inside a
single file until they contradict each other outright:

| said to be missing | where the same file says otherwise |
|---|---|
| MUC group chat | `/join`, `/rooms`, `/nick` - four rows above |
| MAM history | `/history` - three rows above |
| HTTP file upload | `/send` - in the command list |
| avatars | `/avatar` - in the command list |

That is the console. The web app carried **the same list, copied**, where it
contradicted four bullets of its own feature list. Every entry of both was
checked against the code before either was rewritten, and what came out is
shorter and true: MIX, Jingle, blocking, registering an account - and, for the
web app, sending a private word inside a room.

XEP-0077 was the interesting one. Named as missing, and it *is* here - but
pointed at a room, which is what `/holdnick` is (section 7.10), and not at an
account. One word standing for both says something wrong whichever way it is
read.

#### The one that misleads rather than omits

Ratatoskr's XEP-0045 row named four things as **not here**: the configuration
form, moderating, invitations, the affiliation lists. All four have been here
since D124 to D130. Each was looked up in the code before the row was rewritten,
and the one claim that still holds was kept - the rooms do not survive a
reconnect, deliberately, and `XMPPConnection` says why.

**A note saying "not here" about something that is here is worse than no note.**
It is not read as out of date. It is read as a gap, and a gap gets built a
second time.

The console had a smaller version of the same: *"Not here: configuring a room,
destroying one, and a password for a protected room."* Destroying one arrived in
D130. The other two stand, and the console says the second itself, in as many
words, when a join is refused.

#### What the programs already said correctly

The console's built-in `/help` documented all eight of the missing commands. The
program described itself and only the file beside it did not - so the README took
that wording rather than a second one invented for it. Two descriptions of one
thing drift apart; that is the whole lesson of the section above.

Likewise the web app's mark on a private word, whose reason was already written
where it belongs, in the type the frontend reads: **the composer answers the
room**, so an unmarked private line is a trap - an answer meant for one person
going to everybody present.

#### And then the same shape in the file that had just been called current

The three libraries were the assignment. Looking for the shape in the fourth
file was an afterthought, and it was there twice.

`README.md` said **SCRAM-*-PLUS (channel binding): not implemented**, and
`XMPPConnection` picks it first - `PerformScramAsync(..., bind: true)`, with
`TlsServerEndPoint` computing `tls-exporter`, `tls-unique` and
`tls-server-end-point`. The ranking deliberately puts a bound mechanism above a
stronger hash that is not bound, which is the one point in it worth arguing
about, and the table said the whole thing was absent. **Of all the directions to
be wrong about a downgrade defence, that is the worst one**: a reader concludes
the client cannot bind, and goes looking for the gap somewhere else.

And the test server's PubSub was said to be missing node configuration and
access models. Both have been there since D97, the commit that moved the
protocol into Ratatoskr in the first place. Only the third of the three named -
filtered notifications over XEP-0115 - is genuinely absent.

So it is four files and not three, which is why the rule below is written for
all of them rather than for the libraries.

#### What it measured

| what | result |
|---|---|
| Ratatoskr README | XEP-0045 rewritten, XEP-0308 brought up to D135, XEP-0424 added, XEP-0313 given the fault D136 found behind it |
| XMPPConsole README | 8 commands, 3 table rows, 2 false claims |
| XMPPWebApp README | 2 bullets, 1 false claim |
| README.md (suite) | 2 false claims, one of them about a downgrade defence |
| commands documented | **55 of 55**, counted against the switch in `Program.cs` |
| XEPs in Ratatoskr's table | every implemented one but XEP-0004, which is a building block and has no row by design |

Nothing was measured by running anything, and that is the part worth keeping:
**no test goes red when a README stops being true.** Every claim was checked by
hand against the code, one at a time, because that is the only check there is.

---

### D138. Are the far sides current ✅ — two answers, and neither was the one expected

A question, not a plan, and it came apart into three different answers.

| far side | tested against | upstream | |
|---|---|---|---|
| Prosody | 13.0.1 (Debian 13) | 13.0.6, May 2026 | five patch releases |
| ejabberd | 24.12-3+deb13u2 | 26.07, 30 July 2026 | more than a year, five releases |
| the oracle (python-omemo, slixmpp, cryptography, …) | whatever PyPI had that minute | — | none, and that is the problem |

Security first, because that is what the question sounds like and is not what it
turned out to be: the container pulls from `trixie-security` - checked in the
log, not assumed - and Debian's tracker shows no open CVE for either package in
trixie. Prosody's CVE-2026-43504 to 43507 are fixed there. Nothing to do.

#### What the distance actually costs

Not safety. **Validity.**

This repository records a good deal of measured behaviour: that ejabberd drops a
retracted line from a room's archive and Prosody keeps it (D136); that
ejabberd's default room refuses an invitation from anybody but the owner while
Prosody's allows it (D129); that ejabberd names a held nickname where Prosody
answers `<registered/>` without one (D133). Every one of those is a statement
about a version - and **nothing here could ever go red when a peer changed its
mind**, because nothing ever asked a newer one.

Worse, the habit of saying which version had lapsed. "Prosody 13, ejabberd
24.12" stands twenty times across README and this file, and then stops: from
D128 onwards, not once. Every divergence this session wrote down was written
without the one fact that makes a divergence mean anything.

For the record, since it is still knowable: **everything from D128 to D137 was
measured against Prosody 13.0.1 and ejabberd 24.12**, on the developer's WSL
Debian and in the container, which install the same two.

#### The oracle was current by accident, which is not the same as by design

It took the newest of every package on every run. That makes "reproducible" in
the oracle's own README a statement about unpacking and not about what was
unpacked - and it means a release somebody else makes overnight can turn the
nightly red, leaving the first question of the morning to be *whose change was
that*. That question should never have to be asked.

All twenty are pinned now, read out of the nightly that measured 137 of 137
rather than out of anybody's memory, with `--latest` to ignore them
deliberately. And a pin with no matching wheel now **stops the script** instead
of printing a line and carrying on: a half-fetched oracle imports and then fails
far from here, in a way that reads as a fault in the thing being measured rather
than in the measuring, which is the one confusion an oracle exists to prevent.

#### The third lane

`interop (far sides at upstream)`, informational, `continue-on-error`. It is the
counterpart of XMPPWebApp's `submodule-tips` and carries the same warning: a red
there means one of three things - a peer changed a behaviour written down here,
a peer changed something that is genuinely our bug, or ProcessOne moved a URL -
and only the middle one is work on this side.

The two setup scripts fork, and by very different amounts:

- **Prosody**: one package. The upstream build is made for Debian, unpacks into
  the same paths and wants the same dependencies, so `JABBER_PROSODY_UPSTREAM`
  swaps where `prosody` comes from and every line below it stands. The version
  is read out of the repository rather than written into the script - a lane
  that asks "does a newer one still fit" has to follow upstream, and a number
  typed here would stop following it the same day.
- **ejabberd**: a different animal. Debian spreads it over forty-one packages
  and the system Erlang; ProcessOne ships one self-contained 23 MB bundle under
  `/opt` with its own runtime. That looked like the expensive half and turned
  out cheaper: the bundle's launcher works out where it lies (`SCRIPT_DIR`) and
  reaches its own `erts` from there, so unpacking it under a prefix is the whole
  of the relocation. One `sed` remains, and it is the same one Debian needs -
  `INSTALLUSER`, without which the launcher refuses to run as anybody but root.

They join again immediately, because both launchers resolve `CONFIG_DIR`,
`LOGS_DIR` and `SPOOL_DIR` with `: ${VAR:=...}` and leave a set value standing.

And both scripts now **print which peer they set up**, into the log, before
anything is measured against it. That is the cheap half of the finding above:
the note has to be taken where the answer is still known.

#### And it went red in all three lanes at once

The first run of it did, and the cause was one line of mine:

```sh
PROSODY_DEB="$(ls prosody-upstream.deb prosody_*.deb 2>/dev/null | head -1)"
```

`ls a b` exits **2** when one of the two operands does not exist, whether or not
the other one did. `2>/dev/null` hides the message and not the status, and under
`set -euo pipefail` that ends the script - in the Debian branch, where
`prosody-upstream.deb` is never written.

**The interesting part is which lanes it took down.** All three, including the
two that had nothing to do with this work. The version line is the one piece of
D138 that runs in the *old* branch as well, and that is exactly the piece that
had not been tried: the upstream branch was probed in WSL and found good, and
what the change shared with the branch it did not touch was reasoned about
instead of run.

*Fourth time for this shape,* after D130, D134 and D136: something gains a
distinction, and the side that was relying on the old arrangement finds out by
breaking. Here the two branches were written at once and only one was run.

The names are set in their own branches now, where each is known, and both
scripts were then run for real - the text of the actual file, truncated after
the version line so it stops before it wants a port:

| | Debian branch | upstream branch |
|---|---|---|
| Prosody | `13.0.1-1+deb131u` | `13.0.6-1~trixie1` |
| ejabberd | `24.12-3+deb13u2`, 39 packages | `26.07`, one bundle |

The version line is the last line of the truncated script, so its appearing is
the proof that nothing above it fell over.

#### And then the upstream lane went red on its own account

Which is what it is for, and the first thing it caught was mine again. The two
established lanes came back green, so the fix above held; the new one got all
the way through fetching, certificates and configuration, and fell over at
**Start**:

```
/github/home/ejabberd-test/root/usr/sbin/ejabberdctl: 2: exec: /opt/ejabberd-26.07/... not found
```

That is the two-line shim - the one this file's own comment calls "emphatically
not the one to put on the PATH". It was kept off the PATH, and then called by
its absolute path six times in the start section, which had been written long
before there was any branch to choose between.

**A comment is not a mechanism.** `EJABBERD_CTL` was set in both branches and
then used in neither, and nothing says so: a variable that nobody reads is as
quiet as a constant that nobody reads (D137, one file over).

The six calls take `$EJABBERD_CTL` now, and this time the whole script was run,
not the part that changed: the upstream setup was taken end to end in WSL - the
developer's ejabberd stopped first so the ports were free - and it reached its
closing summary, which it only does after the node answers "is running" and the
three accounts are registered. Then the Debian setup was run again to put the
developer's peer back, and it came up as 24.12-3+deb13u2.

#### What it measured

| what | result |
|---|---|
| oracle pinned | 20 packages, all resolving, imports clean - run in WSL, not reasoned about |
| Prosody upstream | 13.0.6-1~trixie1 unpacks into the four paths the script patches |
| ejabberd upstream | the relocated bundle answers `pong` from its own bundled Erlang |
| the new lane | parses, `continue-on-error: true`, both env variables where they belong |

*Not measured:* the lane has never run end to end. It cannot be tried here - a
second Prosody and a second ejabberd would want the ports the first two are
sitting on - so what is proven is every mechanical piece and not the whole. It
is informational and cannot redden the nightly, which is the reason that was an
acceptable trade rather than a corner cut.

---

### D139. Can the security review go ✅ — two halves of one finding, and neither held

The question was whether `docs/grok-review.md` could be deleted: a code review
dated 2026-08-14, marked up afterwards with ✅ for what had been closed, and by
now a year of commits old.

It could not. Finding 2 carried no mark, and it is the review's own top
category.

#### The first half: real attack, wrong platform

> `AltConnectionsResolver` checks only the **initial** URL for `https://`. The
> shared `HttpClient` follows redirects by default, including to `http://`.

The first sentence is true of the code. The second is not true of .NET.
`RedirectHandler.GetUriForRedirect` carries this:

```csharp
// Disallow automatic redirection from secure to non-secure schemes
if (HttpUtilities.IsSupportedSecureScheme(requestUri.Scheme) &&
    !HttpUtilities.IsSupportedSecureScheme(location.Scheme))
    return null;
```

The 302 is never followed, the answer is the redirect itself,
`IsSuccessStatusCode` is false, the fetch gives back nothing. **The chain breaks
at its first link.**

Worth recording how close this came to being believed: the finding was reported
here as open, in both halves, on the strength of reading the code — which is
exactly the move D136 was written about, and the platform was checked only
afterwards. *The report reads the code and the code is not the whole machine.*

#### What was left behind, and is the actual change

The defence was **inherited, unstated and untested**. `_httpClient = new()`
takes a default; nothing in the file says the default is load-bearing; no test
holds it. Whoever put a handler of their own in that field would have removed
the only thing standing between a redirected discovery and a stranger choosing
where the password goes, and nothing would have gone red.

So the handler is written out, redirects stay allowed - https→https is ordinary
and stays inside the XEP - and `MayBeRead` asks the scheme of the address the
answer **came from** rather than the one that was asked for: the MUST of the XEP
at the end of the chain and not only at its start.

#### The second half must not be done as asked

> Bind the `wss://` host to the JID domain, or to an explicit allow-list.

That would break what XEP-0156 is for. A domain putting its XMPP service
somewhere else is the case the specification exists to serve - the XRD example
in the XEP does it, and so does the fixture in this repository's own tests,
where `example.test` answers with `web.example.com`. The XEP's rule is about the
certificate and not about the name:

> send SNI matching the host of the URL from the connection URL and validate
> that the certificate is valid for that host **or** the XMPP domain

which happens where the socket is opened, not in the resolver. A second test
pins the omission so that it stays a decision rather than becoming a gap
somebody closes on a quiet afternoon.

#### And finding 8 had been overtaken

> No `SCRAM-SHA-256-PLUS` / `tls-exporter` (RFC 9266).

Untrue since some time before D138, which is where it surfaced: the ranking puts
a bound mechanism above every unbound one, `PerformScramAsync(..., bind: true)`
is called for them, `TlsServerEndPoint` computes all three binding types. **That
sentence had been copied into the suite's README**, where it said the whole
mechanism was absent - so the review is the source of the one false claim in
D138 that was about a downgrade defence. Struck in the heading, answered in the
bullet.

#### What it measured

| what | result |
|---|---|
| RatatoskrTests | **1374** - 1371 passed, 3 skipped; 1372 before |
| new tests | 2: the final address must be https, and a foreign host must not be refused |

| mutation | result |
|---|---|
| M24: `MayBeRead` always true | **red** - an answer that came over http is read |

*The review stays.* Ten findings, seven closed outright, and the three that are
not each carry their reason. Deleting it would take the reasons with it - and
this entry is the argument: two of its sentences were wrong, and finding that
out took reading the XEP and the runtime, which is work nobody repeats from a
deleted file.

#### And the reason it looked like clutter

Asked a second time whether it could go, the honest answer had changed shape.
With finding 2 closed, only one item in the whole document is left with neither
a fix nor a reason - the password kept as a `string` for the life of the process
- and that is not enough to keep a file for on its own.

What kept it is the annotations, and the thing that made it *look* deletable was
neither its age nor its list: **it was linked from nowhere.** Not from a README,
not from here. A security review lying unreferenced in a docs folder reads as
something left behind, whatever is in it.

So it has a status section at the top now - what is closed and what is
deliberately not - and the console's README points at it from its Security
notes, where the trade-offs it explains are listed one line each. Findability
was the actual complaint; the file was only the thing it landed on.

#### The last unanswered one, answered

The password kept as a `string` for the life of the process was the one item in
the document with neither a fix nor a reason. It is a named trade-off now rather
than a fix, and the reason it is one is worth having written down: **SCRAM needs
the password at every authentication and not only the first.** `_saltedPassword`
caches the PBKDF2 result, and reuses it only while password, salt and iteration
count all still agree - and the server decides the last two. Dropping the field
therefore means asking the caller again whenever a server changes them, which is
a callback in the API rather than a change to a field, and an API that can wake
up demanding a password is a hazard of its own. `SecureString` is not the
answer; Microsoft advises against it on .NET Core.

And the cost is stated rather than implied, because it is smaller than it looks
and not zero: whoever can read this process already has the session, the
SaltedKey and the OMEMO identity - everything for **this** account. What the
plaintext password adds is worth something **elsewhere**, wherever it was
reused. That, and not this session, is what is traded away.

**Nothing in the document is unanswered now** - which is deliberately the weaker
claim than "everything is fixed". Six things are left standing on purpose, and
the point of writing the reasons is that somebody can disagree with them later
without first having to rediscover what they were.

---

### D140. PDFs in the archive ✅ — kept without being shown

```
The file …yurdakul_eichen,-forschen,-fuehren-(online).pdf shared in
zeropage@jabber.ccc.de was not stored: application/pdf is not a kind of file
this archive keeps
```

`MediaStore` kept pictures, video and audio and nothing else, and the reason is
in the class remarks rather than in the list:

> a stored file that the browser treats as a document is script running as this
> page

A PDF is precisely that. It is also, obviously, a thing people share.

**The answer was already in the serving path.** `ContentTypeForName` looks a name
up in a *second* list, and what is not in it comes back as
`application/octet-stream` with `Content-Disposition: attachment` - "a type this
program does not vouch for is not opened in a tab". So the two lists are not two
spellings of one idea: one says what may be **kept**, the other what may be
**opened**.

`application/pdf` goes in the first and stays out of the second. It is stored,
it is served as a download, and it is never a document in this program's origin.
The rule the class states is not weakened at all - what changed is that a file
can now be kept without being shown, which the design allowed for and nothing
had used.

*The danger is that this looks like an oversight.* Somebody tidying up will see
one list with `.pdf` and one without and make them agree - which would undo the
safety without touching the entry that granted it. Hence a test whose failure
message says so, and a note in both lists pointing at the other.

| what | result |
|---|---|
| XMPPWebApp | **175** - 170 passed, 5 skipped; 174 before |

| mutation | result |
|---|---|
| M25: `.pdf` added to the served-inline list | **red** - a stored PDF opens in a tab |

---

### D141. The pins catch up with NUnit 5 ✅ — and a correction to a commit message that cannot be edited

"Update the .NET dependencies" turned out to be mostly a pin problem. The one
csproj that belongs to this repository was already on NUnit 5.0.0,
NUnit.Analyzers 4.15.0 and Microsoft.NET.Test.Sdk 18.10.1 (`703b730`). The five
submodules carried the same work in their own repositories, and this repository
pointed behind **all five** - Hermod by 304 commits, Styx by 14, the other three
by the one commit each that did their NUnit 5 pass.

| | before | after |
|---|---|---|
| NUnit | 4.6.1 in five projects, 5.0.0 in one | 5.0.0 everywhere |
| NUnit.Analyzers | only this repository | all six test projects |
| Microsoft.NET.Test.Sdk | 18.9.0 to 18.10.1 | 18.10.1 everywhere |

Against NuGet nothing was left once the pins moved: `--outdated` reports no
updates for the suite, for XMPPConsole or for XMPPWebApp. On the frontend two of
three were inside the ranges `package.json` already allows and moved.

#### The third one, and what the outdated column does not show

typescript was left at 5.9.3 because the column offered 7.0.2, and that is the
rewritten compiler rather than a patch. The reasoning was sound and the premise
was wrong: **6.0.3 exists.** It is not the `latest` dist-tag, which is where
`npm outdated` looks, so a stable release sat between what was installed and
what was offered and never appeared in the column at all. Asked directly, the
stable 6.x line is 6.0.2 and 6.0.3.

6.0.3 is the last of the JS-based line, so it takes the language and compiler
changes without taking the port. `tsc --noEmit` clean, webpack 5.111.1 builds,
38 of 38 node tests. 7.0.2 still stays, now for a smaller reason: one major
version rather than two.

The install then surfaced something no version column shows. `npm audit` named
**fast-uri 3.0.0-3.1.7**, a moderate advisory about inconsistent host case
normalisation via percent-encoded octets, reached transitively through
webpack's schema validation. `npm audit fix` took it to 3.1.8 and touched
nothing else; the typecheck, the bundle and the tests were run again afterwards,
because a lockfile change nobody re-measured is a lockfile change nobody has
tested.

**A sweep that reads only the outdated column misses both** - one because the
newest stable is not always tagged latest, the other because a vulnerability is
not a version number.

#### The hazard NUnit 5 brings, looked for rather than assumed

`Assert.ThrowsAsync` and `CatchAsync` return a `Task` now. **One that is not
awaited is an assertion that never runs** - the test goes green whatever the
code does, which is the worst failure a test can have, because it is
indistinguishable from success.

NUnit2059 catches it, and every test project has the analyzer now. The check was
still made directly, across all six:

| what | result |
|---|---|
| every `Assert.ThrowsAsync` / `CatchAsync` / `MultipleAsync` awaited | yes, without exception |
| `async void` tests | none - every occurrence of the phrase is a comment warning about it |
| NUnit analyzer warnings | **0** in all four buildable test projects |

#### And then the nightly went red, four times out of 137

The pin move broke the suite, and the lane that found it is the one that exists
for exactly this. **133 of 137 in all three lanes, the same four everywhere** -
`EjabberdDialsUsAndTheAnswerArrives`, `ProsodyDialsUsAndTheAnswerArrives` and
`ThePeerTakesTheReturnPathWeOffered` twice. The same count against Debian's
peers as against upstream's, which settles in one line that it is not a peer.

All four fail identically, and not in the federation: our own client cannot
open a `wss://` connection to our own server.

```
The SSL connection could not be established
Received an unexpected EOF or 0 bytes from the transport
```

Ten to thirty milliseconds. The socket is accepted and then goes away.

**It cannot be reproduced on this machine, and that is not a Windows quirk.**
The four rounds probe whether the far side can dial *in* and skip when it
cannot (D105) - so they skip on Windows *and in WSL*, and run only in the
container where the peers are native on the same loopback. A local 1374 / 175 /
29 / 2 / 38 says nothing whatever about them. Four nightly runs were the
measuring instrument, at about three minutes each.

#### Two wrong answers before the right one

**Hermod, by timeline.** The last green nightly ran at 09:24 UTC, so its
submodules-at-master lane had seen Hermod at `22768a4a` (2 Oct, 16:26 CEST).
The pin moved it to `416fcd06` - 33 commits later, all from that afternoon, 28
of them in the library. The reasoning was good and the answer was wrong: rolled
back, the nightly came out 133 of 137 again. Hermod is cleared by trying it, and
the pin went straight back forward rather than sitting behind on a dead
hypothesis.

*Styx was cleared more cheaply:* its three afternoon commits touch `StyxTests`
and nothing else.

**Then the certificate, and a measurement that measured nothing.** What was
left was this repository's own `703b730`, which had added, for NUnit1032:

```csharp
_ca?.Dispose();
_ourCert?.Dispose();
```

in the teardown of the file the four failures live in - and it had never been
exercised, because it was written at 15:58 UTC and the only nightly before mine
ran at 09:24.

Taking the two calls out, I reported that no NUnit1032 came back. **It did.**
The rule is an `error`, not a warning; I grepped for `warning NUnit1032`, found
none, and called it clear - then never looked at the error count again. And the
build I did look at was **incremental**, so it had not recompiled the file at
all and said `0 Fehler`. With `--no-incremental` it says 2.

So all three jobs failed at Build and reached no test. The hypothesis was not
rejected - **it was never put**, and the run that looked like a rejection
reported no numbers at all, which was the clue.

*That is D136's trap from the other side:* there a `--no-build` run gave a false
red, here an incremental one gave a false green. **A measurement that did not
recompile measured the state before the change.**

#### The answer

With NUnit1032 suppressed where the two fields are declared, and the reason
beside it, the nightly comes out **137 of 137 in all three lanes**. So the
disposal was the cause, and it is a measurement now rather than the last name
left standing.

`_ourCert` is not this fixture's to dispose. It goes to `XMPPServer` as its
certificate and into the closure `AliceAsync` uses to check the server's
thumbprint from the client side. Disposing it is pulling a certificate out from
under a live TLS listener, which is precisely what the error text describes. The
handle now goes with the process instead - one test run, and the cheaper of the
two mistakes.

*(Measured in D148: `_ourCert`, because of a process-wide cache in Hermod.)*
*Not separated:* both fields were suppressed together, so which of the two did
the damage is unmeasured. `_ourCert` is the one the reasoning names; `_ca` is
captured by `TrustsTheTestCA` and may be just as unsafe. One more nightly would
tell, and nothing turns on the answer.

**The rule worth keeping:** an analyzer rule that is an error is not found by
grepping for a warning, and a build that was not forced to recompile has not
seen the change. Both halves of that sentence cost a nightly run each.

#### Why a pragma and not an .editorconfig

Hermod answers NUnit1034 with a scoped `.editorconfig` entry, and that is the
house style for a suppression. This one is a `#pragma` at the two fields
instead, decided on purpose: an `.editorconfig` line switches the rule off for
a whole directory, and with it for every field added later that genuinely
*should* be disposed in a teardown. The pragma reaches two declarations in one
file and nothing else.

Written down because the two now look inconsistent, and the next person to
tidy up will want to make them agree - which is the D140 shape exactly: one
list with `.pdf` and one without invites somebody to harmonise away the thing
that made it safe.

*What the XMPP projects do not need:* Hermod's NUnit1034 suppression. All six
`AForeignPeer*` base fixtures are `abstract`, checked rather than assumed, so
the rule cannot fire here and copying the line would be ballast.

#### What it measured

| lane | Prosody | ejabberd | result |
|---|---|---|---|
| pinned submodules | 13.0.1-1+deb131u | 24.12-3+deb13u2 | **137 of 137** |
| submodules at master | 13.0.1-1+deb131u | 24.12-3+deb13u2 | **137 of 137** |
| far sides at upstream | 13.0.7-1~trixie2 | 26.09 (ProcessOne) | **137 of 137** |

Hermod stands forward at `416fcd06` after all, and the dependency update is
whole.

#### A commit message that is wrong, and cannot be put right

Another session reported two errors in Ratatoskr's `ab947db`. **One is real and
one is not**, and the difference matters, because acting on the report as given
would have written a new error into the history.

**Real.** The message says *"Three of the four sites read a property off the
result and stopped compiling; the other two ... compiled"*. Three plus two is
five. Counted at the diff:

| file | the call | what happened |
|---|---|---|
| `DowngradeProtectionExchangeTests` | `var thrown = …`, reads `.Message`, `.Cause`, `.IsAnswerableByConfiguration` | did not compile |
| `NegotiationTimeoutTests` | `var error = …`, reads `.Message` | did not compile |
| `ChannelBindingExchangeTests` | result discarded | compiled, never ran |
| `MessageReplyTests` | result discarded | compiled, never ran |

Two and two. "Three" should read "Two".

**Not real.** The report also said the message's *"this project's own 7 -> 4"*
should be 7 -> 3. It should not. A `--no-incremental` Release build of
RatatoskrTests gives **four** warnings of its own: CS8604 in
`CarbonSpoofingTests`, CS8602 in `OmemoWireFormatTests`, and CA1416 in
`ServerHardeningTests` and `SignedPreKeyRotationTests`. The seven before were
those same four plus the **three** CS8602 in `OwnIqHandlerTests` that NUnit 5's
nullability annotations removed - which the message names itself. 7 − 3 = 4, and
the message is right.

*The before figure could not be built to confirm it:* a detached worktree of
Ratatoskr has no Hermod and no Styx beside it and fails with 101 errors. What
corroborates the seven is this project's own record - the September build output
in D136's working notes lists exactly those seven lines.

#### Why the message stays as it is

Correcting it means amending the tip of a published branch and force-pushing.
`ab947db` has been built by CI and is pinned by this commit, and a rewrite on
the strength of a report that was half wrong is how a correction becomes a
second error.

So it is answered here instead, which is what this repository already does with
`grok-review.md`: *the text is the document as it arrived, and disagreements are
answered in the working notes rather than silently edited in.* A commit message
is a stronger case for that rule than a review is - it is the one piece of
writing in a project that is **meant** to be immutable.

**The rule worth keeping:** a report about a mistake is a claim like any other.
Both halves of this one were checked before either was acted on, and only one
survived - which took a build and a diff, and would have taken a force-push to
undo.

#### What it measured

| what | result |
|---|---|
| RatatoskrTests | 1374 - 1371 passed, 3 skipped |
| XMPPWebApp.Tests | 175 - 170 passed, 5 skipped |
| XMPPConsole.Tests | 29 - all passed |
| conformance gate | 2 of 2 |
| frontend | 38 node tests, typecheck clean, webpack 5.111.1 builds |

All of it after the pins moved, and none of it before.

### D142. The pins at master again ✅ — an API that moved, a checkout that was not what it said, and an hour the calendar took

"Update all submodules", twelve days after D141 closed. Fetched, three of the five
had nothing new: Ratatoskr, XMPPConsole and XMPPWebApp stood at their master.
Styx was 19 commits behind, Hermod 172.

#### The lane that had already said it

The nightly of 14 October was red, and only in one lane: **submodules at
master**, at Build, before any test. The pinned lane and the upstream-peers
lane were green on the same commit, which says in one line that nothing here
had changed - the far side of a pin had.

```
WebSocketServerLinks.cs(822,40): error CS0115: 'S2SWebSocketListener.ProcessTextMessage(…, AWebSocketServer, …)': no suitable method found to override
XMPPServer.cs(1277,34):          error CS0115: 'XMPPWebSocketServer.ProcessTextMessage(…, AWebSocketServer, …)': no suitable method found to override
```

Hermod `ae786551` split the WebSocket protocol out of the TCP server:
`AWebSocketEndpoint` speaks it without a listener, and `AWebSocketServer` is now
an endpoint that owns one. Every override and every event delegate takes the
endpoint since. Ratatoskr had not followed, so **a plain move of the Hermod pin
would have broken this repository's build** - the lane exists to see that a
day before anyone pins it, and it did.

The first answer was to stop Hermod one short, at `ae786551`'s parent
`7267e5af`, the last revision before the change. The better one was to follow the API: Ratatoskr `b8b4177` changes five parameter
types and nothing else - the two `ProcessTextMessage` overrides and the three
connection handlers. Both listeners stay `AWebSocketServer`, because they still
own their listener, and `XMPPSession` keeps the server it is handed, which is
one.

#### A checkout that was not the one .gitmodules describes

The first full build of the solution failed twice over, on `Styx.dll` being
used by another process, and the cause was not in any of the five changes.
**`libs/XMPPConsole/libs/` and `libs/XMPPWebApp/libs/` were checked out** -
both applications' own Hermod, Styx and Ratatoskr, six submodules that
`.gitmodules` says nothing in this repository may init.

What that does is exactly what it warns of, and more quietly than expected:

| | nested libs/ present | nested libs/ empty |
|---|---|---|
| XMPPConsole, XMPPWebApp build against | their own Ratatoskr `f8fce75`, Hermod `3bc56fdb` | `libs/Ratatoskr`, `libs/Hermod` - the pins |
| Styx, Hermod, Ratatoskr built | twice, into the same `build/windows` | once |
| warnings | 873 | 5 |
| result | `MSB3030` / `CS2012` on `Styx.dll` | 0 errors |

The collision was the lucky half. Without it the build would have gone green
while **two of the applications in the solution never saw the pins being
tested** - the same shape as D141's incremental build, a measurement of
something other than the change. All six were clean and deinitialised; `git
submodule update --init` in either application brings them back.

#### An hour the calendar took

One test failed in 4597, in Hermod:

```
Validity_IsTheTotalLifetime_StartingOneDayInThePast
  Expected: 13.00:00:00 +/- 00:00:02
  But was:  12.23:00:00
```

`X509Certificate2.NotBefore` and `NotAfter` are local times, and the difference
of two local times is short by an hour when a clock change lies between them.
Thirteen days from 14 October end after the 25th. The certificate was right;
the subtraction was not. **The test existed under the old pin as well** - it
fails in the thirteen days before every change to or from daylight saving time,
and only then, so on the day of an update it looks like the update. Hermod `b4c713b6` measures in UTC.

#### And the README contradicted itself about channel binding

Issue #1 asked about the three channel-binding types. The authentication table
had the `-PLUS` mechanisms preferred and bound; the limits further down still
said they were missing, and the SCRAM table knew only the one type that does
not work. Now there is a section of its own with all three, by RFC and TLS
version, and what they mean against Prosody and ejabberd (D108): **over TLS 1.3
this client has no binding either far side accepts.**

Where the platform stands was looked up rather than remembered, since the
expectation was that .NET 11 would bring an exporter. It does not.
`SslStream.ExportKeyingMaterial` passed API review on 29 Sep 2026
(dotnet/runtime#112529), milestone *Future*; on 15 Oct it is in neither
`release/11.0` (RC2) nor `main`, which is already 12.0. What .NET 11 brings is
`TlsContext`/`TlsSession`, without an exporter. Answered on the issue in those
terms, together with why BouncyCastle - which has one - is not a reason to
change TLS stacks for a single binding type.

*Also stale, and found on the way:* `.gitmodules` still explained why
XMPPWebApp is **not** in the solution. It has been since `a6f27cd`.

#### Still open

XMPPConsole and XMPPWebApp pin their own Hermod `3bc56fdb` and Ratatoskr
`f8fce75`. Nothing here notices, since both build against `libs/` in this tree -
but a plain clone of either builds against those, and whoever moves their
Hermod past `ae786551` needs Ratatoskr `b8b4177` with it, or meets the same
CS0115. That belongs in the two repositories, from clones of their own; it
cannot be done here without checking out what this repository forbids.

#### What it measured

| what | result |
|---|---|
| solution build, Release | 0 errors, 5 warnings |
| HermodTests | 4597 - 4596 passed, 1 skipped, after `b4c713b6` |
| RatatoskrTests | 1374 - 1371 passed, 3 skipped |
| StyxTests | 634 - 633 passed, 1 skipped |
| XMPPWebApp.Tests | 175 - 170 passed, 5 skipped |
| XMPPConsole.Tests | 29 - all passed |
| conformance, locally | 137 - 18 passed, 119 skipped (D105) |
| nightly on `980dd2b`, all three lanes | **137 of 137** |

Pins: Hermod `b4c713b6`, Ratatoskr `e0e2aca`, Styx `80074364`.

---

### D143. A server asked for the wrong name ✅ — and Hermod was right to refuse

The Actions page showed three red nights in a week, and they looked like one
flaky suite: the same commit green, red, green. They were three different
things, and **all three in one lane** - `interop (submodules at master)`, which
moves the submodules to their master tips at run time. The suite's own commit
did not change between the nights; Ratatoskr's, Hermod's and Styx's masters
did. The pinned and upstream lanes were green on every one of those days.

| night | what | since |
|---|---|---|
| 24 Oct | `APicturePublishedCanBeFetchedBySomebodyElse`, a 10 s timeout, beside a failed NuGet download | green again the next night with nothing changed: a transient |
| 27 Oct | build: Ratatoskr made an OMEMO API async, `OmemoOracleTests` still called it synchronously | followed on the 28th in `52f4559` |
| 30 Oct | `APingOverABidirectionalStream`, against Prosody **and** ejabberd | this entry |

#### 421, from our own server, to our own client

```
The server returned status code '421' when status code '101' was expected.
```

421 is Misdirected Request. Hermod gained it on 29 October in `6c94974d`,
*"HTTP/1.1 refuses a request for an origin its certificate does not cover"* -
RFC 9110, Section 7.4: a request for an https resource "MUST be rejected unless
it has been received over a connection that has been secured via a certificate
valid for that target URI's origin". The first nightly after was the 30th.

**Hermod is right, and the round was relying on the check being absent.**
`APingOverABidirectionalStream` builds up with `BuildUp(bidi: true)` - not
`reachable` - so the server is `jabber.test` with a certificate for
`jabber.test`. `AliceAsync` connected to `Server.Uri`, which is always
`wss://localhost:<port>`. The client pins the certificate by its fingerprint,
so TLS never noticed the names disagreeing; the HTTP layer now does.

*Why only that round:* it is the only caller of `AliceAsync` that is not
`reachable`. Every other one uses `reachable: true`, where the domain is
`localhost` and so is the certificate - so name and certificate agreed, by
coincidence of the set-up rather than by anybody's intention. The D130 shape
once more: **a thing that works for the wrong reason breaks when the reason is
corrected.**

*Why it mattered more than a tips-lane curiosity:* the pinned lane was green
only because the Hermod pin predates `6c94974d`. The next Hermod pin move would
have turned the pinned lane and the gate red with it.

*On the number:* this entry is D143, and the Ratatoskr commit that carries its
code, `23e9e86`, says D142 in its subject. D142 was already taken, on 15
October by `48a4c96` - the number here was worked out from where this session
had last stopped, D141, instead of being looked up. The comments and the README
row were corrected in a follow-up; the published subject is left as it is, for
the same reason D141 left `ab947db` alone.

#### The fix: the client names the origin and dials the address

`XMPPConnection.DialAddress` in Ratatoskr (`23e9e86`): the address the TCP
connection goes to, given by hand instead of asking DNS. The endpoint keeps
naming the origin, so SNI and the Host field say `jabber.test`; only the port
of the endpoint is used. It is what any client does after a DNS answer, with
the answer supplied. `AliceAsync` now names `Server.Domain` and dials the
loopback - for the reachable rounds that changes nothing, since there the
domain already is `localhost`.

The other direction was on offer and was not taken: Hermod's
`IsAuthorityServed` predicate, passed through Ratatoskr's server, would have
let the test say "serve localhost too". It is Hermod's documented way out of
the default - and it would have put a switch into a public API that turns an
RFC MUST off, so that a test could keep asking for the wrong name. Asking for
the right one was the smaller change in the end.

#### Measured here, this time, before the nightly

D141 sent a hypothesis to the nightly four times. This one was reproduced
locally first, because `APingOverABidirectionalStream` is not `reachable` and
needs no inbound path - it runs in WSL against WSL's own peers.

The first attempt measured nothing, and said so. WSL's git sees the Windows
working tree's CRLF as changes and refused to check Hermod out (*"Please commit
your changes or stash them"*), so both runs went against the old Hermod. The
script printed *"contains 6c94974d: NO"* in its first line, which is the only
reason two green "2 of 2" did not read as success. Checking Hermod out from the
Windows side and running the tests in WSL:

| Hermod | `AliceAsync` | result |
|---|---|---|
| `4f116936` (has `6c94974d`) | old, dials `localhost` | **2 of 2 red**, 421 - word for word the nightly's error |
| `4f116936` | new, names `Server.Domain` | **2 of 2 green** |
| `4f116936` | new - all federation rounds | **10 of 10**, none skipped |
| `a75cc0d2` (the pin) | new - all federation rounds | **10 of 10**, none skipped |

*None skipped* is new: a month ago the four inbound rounds skipped in WSL. With
the peers freshly set up inside WSL, everything there is loopback and they can
dial in - which makes WSL a place where the whole federation set can be run,
and not only the container.

*The peers needed setting up first:* both were down and both test CAs had
expired, the certificates being minted for 30 days. The setup scripts renew
exactly that case.

#### What it measured

| what | result |
|---|---|
| RatatoskrTests | 1436 - 1433 passed, 3 skipped, built `--no-incremental` |
| new tests | `TheOriginIsNamedAndTheAddressIsDialled`, `AStreamThroughADialAddressCompletes` |
| conformance gate | 2 of 2 |

| mutation | result |
|---|---|
| M26: the dial address is ignored | **red** in both - the name never resolves |
| M27: the handler path loses the certificate check | **red** in both - the platform refuses the self-signed certificate |

*Noticed on the way, and left:* Ratatoskr's own TLS tests give their
certificates `localhost` as a second name. That is why they pass a check of
this kind already, and it is the same coincidence as the reachable rounds -
harmless, but it means they do not test what a server keeping to Section 7.4
would do with a wrong name. The new tests use a certificate for one name only,
on purpose.

### D144. .NET 11 ✅ — four sessions, one order that was not a choice

On Achim's word, on 11 November 2026, everything moves to .NET 11. Four
Claude sessions ended up working on it at the same time, and the split was
settled between them before the second commit, not after it:

| repository | moved by | commit |
|---|---|---|
| Hermod, Styx | the session that moved the OCPP/WWCP libraries, the night before | Hermod `0280a251` (merge of `62704cc1`), Styx `2874a327` + `836bc075` |
| Ratatoskr | the XMPPWebApp session | `8ed05eb`, and a README row from here: `afe28ec` |
| XMPPWebApp | the XMPPWebApp session | `02fcb7d` |
| XMPPConsole | an XMPPConsole session of its own | `8953b6f` |
| this suite | this session | this commit |

*The order was not a choice.* An SDK 10 cannot even read a project that says
`net11.0` (NETSDK1045), and a `net10.0` project cannot reference a `net11.0`
one (NU1201). So Hermod and Styx first, then Ratatoskr, then everything that
references Ratatoskr - and the pins move in the same commit as the target
framework, because neither half builds without the other.

*Ratatoskr's nightly on 11 November was red, and should have been.* It builds
against Hermod master and Styx master as sibling checkouts, so at 09:51 it
fetched two projects that already said `net11.0` and built them with
`setup-dotnet 10.0.x`: NETSDK1045 on `Hermod.csproj` and `Styx.csproj`, before
any of Ratatoskr's own code was looked at. `8ed05eb` puts its workflows on
11.0.x. The same applies here regardless of what the suite itself targets: the
lane `against-ratatoskr-master` moves the submodules at run time, and would
have read net11 projects with a .NET 10 SDK the same way.

#### What changed here

- `XMPPConformanceTests.csproj`: `net11.0`.
- `ci.yml` and the three jobs of `nightly.yml`: `setup-dotnet` with `11.0.x`.
  The ci.yml comment that cites "Debian 13, .NET 10.0.302, 0 errors" now says
  that this was a measurement on .NET 10, and that the leg speaks for itself
  from here on.
- Pins: Hermod `a75cc0d2 -> 0280a251`, Styx `1262aa28 -> 836bc075`, Ratatoskr
  `91a2b6c -> afe28ec`, XMPPConsole `be4816e -> 8953b6f`, XMPPWebApp
  `94f37df -> 02fcb7d`.

The Hermod step is the one D143 prepared for: it is past `6c94974d`, the 421
check, and `AliceAsync` already names the origin and dials the address.

*Not changed:* the suite's own packages. It references no
`Microsoft.Extensions.*` directly; NUnit, its analyzers and the test SDK are
not tied to the runtime version.

#### Checked against the platform rather than carried over

Two statements in Ratatoskr were about .NET 10 and were measured again on the
reference pack 11.0.0:

| claim | .NET 10 | .NET 11 |
|---|---|---|
| `SslStream` has no TLS exporter (so no `tls-exporter` channel binding, RFC 9266) | true (10.0.11) | **still true** - no name containing *Export* or *Keying* in `System.Net.Security.dll` |
| the BCL has no X25519 (so OMEMO needs BouncyCastle) | true | **no longer true** - `X25519DiffieHellman` is new; there is still no Ed25519 |

The first is `afe28ec`, the README row now naming the assembly, the version
and the date. The second is the XMPPWebApp session's, in `8ed05eb`'s comment on
the BouncyCastle reference: BouncyCastle stays, because XEP-0384 needs both
curves and .NET 11 has one.

Styx found the one behavioural change of .NET 11 that has bitten so far
(`836bc075`): a cast of a `double` to a `decimal` is exact now, 11.9 becomes
11.900000000000000355271367880. Searched for here: neither Ratatoskr, nor
XMPPConsole, nor this suite converts a `double` to a `decimal` anywhere.

#### What it measured

| what | result |
|---|---|
| this suite, Windows, `--no-incremental` | built, 0 errors; 137 - 23 passed, 114 skipped (no far sides on Windows), 0 failed |
| RatatoskrTests on `8ed05eb` (XMPPWebApp session) | 1446 passed, 3 skipped, 0 failed |
| RatatoskrTests here, net11.0, independently | 1446 passed, 3 skipped, 0 failed, 9 m 11 s - on this session's own net11 change of `1eaadf8`, which was then dropped for `8ed05eb`; the two differ only in `Microsoft.Extensions.Logging` 10.0.14 vs 11.0.0 and comments |
| XMPPWebApp tests on `02fcb7d` (XMPPWebApp session) | 248 passed, 5 skipped |
| XMPPConsole tests on `8953b6f`, built here in the suite tree against Ratatoskr `afe28ec` | 29 of 29 |
| the far sides, WSL, SDK 11.0.100, Release `--no-incremental` | **137 of 137, none skipped** - Prosody and ejabberd set up anew, the OMEMO oracles fetched at their pins, 50 s. Run after `ab25416`, once Achim had put the 11.0.100 SDK into WSL; until then WSL had 10.0.401 only |

*Noticed in that run, and left:* on Linux, and only there, `dotnet test` now ends with *"VSTEST_ARTIFACTS_DIRECTORY environment variable was not found ... most likely caused by an outdated Microsoft.NET.Test.Sdk package reference"*. The reference is not outdated in any sense that helps: 18.11.0 here, and 18.11.1 - the newest on NuGet on 11 November - was tried and prints the same line. The run is not affected; the line is the SDK's, not ours, and it is left until a Test.Sdk exists that it is actually asking for.

#### The mirrors had fallen behind, and nobody had noticed

`git1` and `git2` of this repository were still at `703b730`, 3 October - 17
commits behind GitHub. Every push since then had gone to `origin` alone. They
were a fast-forward away and have been pushed along with this commit. *For
the way of working:* in a repository with three remotes, a push goes to all
three, every time; the XMPPWebApp session pointed it out for Ratatoskr, where
the clone under `libs/` had no `git1` configured at all.

*Not this repository's to fix:* janus3 has no .NET 11 SDK, so its
`updateAndBuild.sh` stops as soon as it fetches `net11.0`. The XMPPWebApp
session told Achim.

### D145. Prosody shut its open archives to strangers ✅ — and the round had been asking a "can" as a MUST

From 3 December 2026 the nightly was red in all three lanes, seven nights
running, with one test and one far side: `ARoomsArchiveIsOpenToWhoeverMayEnter`,
against Prosody. 136 of 137 green, ejabberd green, the suite unchanged since
`01932fb`.

#### What changed, and where

Not here. Between the last green night (1 December) and the first red one,
Debian moved Prosody from `13.0.1-1+deb13u1` to `+deb13u2`, and on 2 December to
`u3`: the patches of Prosody's advisory
[2026_8112eaa9](https://prosody.im/security/advisory_2026_8112eaa9/). One of them
is *"MUC: Forbid unaffiliated non-occupant MAM queries by default"*: a JID that
is neither in the room nor affiliated with it gets `forbidden` from the room's
archive, open room or not, unless `muc_mam_allow_unjoined_queries` is set - and
a password-protected room refuses regardless. The upstream lane went red with
the same test, so upstream 13.0.x has it too.

#### Prosody is within the XEP. The round was not.

XEP-0313's MUST is a condition: the archive *"MUST check that the user
requesting the archive has the right to enter it at the time of the query and
only allow access if so"*. Without the right to enter, no archive. It does not
oblige a service to answer everybody who has the right; the open case is only
*"can generally be accessed by any users (including those who have never
entered the room)"*.

The round's first half asked exactly that "can", from an account that had never
been in the room, and asserted an answer. It was green as long as both services
happened to allow it - D132 even wrote *"both services are right to hand it
over"*, which was true of what they did and said more than the XEP does. The
D127 shape again: an observation written down as a requirement, found out the
day the observation changed.

#### The round now

`ARoomsArchiveShutsWithTheRightToEnter`, region 20 of `AForeignPeerRoomTests`:

1. The stranger's query is still made - and **reported, not asserted**. The
   line in the log says which of the two the service chose.
2. She **joins** the room and asks: that must be answered, with what was said
   in it. Every service with a room archive owes that to an occupant.
3. She is **banned** - outcast and out of the room, which she sees as the room
   leaving her - and asks again: that must be refused.

Step 2 against step 3 is the MUST: the same archive, the same asker, the same
query, and the right to enter taken away in between.

*The other way was on offer and was not taken:* setting
`muc_mam_allow_unjoined_queries = true` in `tools/prosody/setup.sh` would have
turned the lane green by testing a Prosody configured against its own new,
safer default - for a test that would still have asked what the XEP does not.

#### What it measured

In WSL, against Prosody **13.0.8** from packages.prosody.im (the upstream
branch of the setup, which has the patch - WSL's apt index still serves the
unpatched Debian package, and refreshing it needs root) and ejabberd 24.12:

| what | result |
|---|---|
| the stranger, Prosody | *keeps an open room's archive from somebody who has not joined it* |
| the stranger, ejabberd | *shows an open room's archive to somebody who has not joined it* |
| the round | 2 of 2 |
| M28: the ban left out | **red** against both |
| the suite | 137 of 137, none skipped |

### D146. A far side from an old index says so ✅

Both setups fetch their far side with `apt-get download`, which needs no root -
and so never refreshes the package index either. They take whatever the index
named the last time somebody with root ran `apt-get update`. In WSL that had
been 21 November: while the nightly measured Prosody `13.0.1-1+deb13u3` with
the patches of D145's advisory, a local run set up `u1` without them. The
setup said so, in its version line, and nobody compares that line with
anything.

`tools/apt-index-age.sh`, sourced by both setups before they fetch: it reads
the `Date:` of the trixie-security `InRelease` - the date Debian published it,
not the file's mtime, which apt takes from the server - and warns when it is
two days old or more (`APT_INDEX_MAX_AGE_DAYS`), or when there is no security
index at all. The warning names the fix, `sudo apt-get update`, and the same
from Windows, `wsl -u root apt-get update`.

*A warning and not a failure:* an old index still sets up a working far side,
and the CI containers run `apt-get update` before every setup and never see it.
It is for the developer's machine.

*Fixed by hand first:* `apt-get update` as root in WSL, Prosody set up again -
`u3`, the same as the nightly; the suite 137 of 137.

*Correction (D147):* the setup **said** `u3` and ran **13.0.8** - the upstream
package from D145's run was still in `debs/` and was unpacked last. The 137 of 137
above was against 13.0.8. Measured against the real `u3` in D147: 137 of 137.

| what | result |
|---|---|
| fresh index (published the same day) | no warning |
| `APT_INDEX_MAX_AGE_DAYS=0` | the warning, with the date |
| `tools/prosody/setup.sh`, `tools/ejabberd/setup.sh` | both through, exit 0 |
| the suite in WSL | 137 of 137 |

*Noticed on the way, and left:* `tools/ejabberd/setup.sh` ends with exit 4 and
*"The ejabberd node 'ejabberd@localhost' is already running"* when ejabberd is
still up from an earlier run; the Prosody setup stops its predecessor itself.
The printed stop command, then the setup again, is the way through - as before.

### D147. A setup that says what it set up ✅ — and D146's "u3" was 13.0.8

Asked for: `tools/ejabberd/setup.sh` should end its predecessor itself instead of
stopping with *"already running"*. It turned out to be one of three things, and
the third one undid a measurement of D146.

#### 1. "status" is not "gone"

The setup did stop the old node - `ejabberdctl stop`, then a loop until
`status` fails. But `status` answers through an RPC, and that fails as soon as
the node stops taking calls, while its `beam.smp` is still running and its name
still sits in epmd. `start` checks exactly those two (`check_start` in
ejabberdctl), so the loop let it through early. Measured: three setups back to
back, the third ended with exit 4.

The loop now waits until `status` fails **and** no `beam.smp` under `$ROOT` is
left, and a node that has not gone after 30 seconds is ended by `pkill`, the
way the Prosody setup ends its predecessor. Six setups back to back: six times
exit 0.

#### 2. Everything ever fetched was unpacked, and the last one won

Both setups downloaded into `debs/` and unpacked `for f in *.deb` into `$ROOT`,
and neither emptied either. After an upstream run (`JABBER_*_UPSTREAM`, D138),
`debs/` held the upstream package beside the Debian one - and in Prosody's case
two Debian versions as well, `u1` and `u3`. The version line named the package
the run had *chosen*; what ran was whichever the glob unpacked last.

| setup after an upstream run | said | ran |
|---|---|---|
| Prosody, Debian | `13.0.1-1+deb13u3` | **13.0.8** (Prosody's own log: *"Hello and welcome to Prosody version 13.0.8"*) |
| ejabberd, Debian | `24.12-3+deb13u2 (Debian)` | nothing: the upstream launcher, a two-line shim to `/opt/ejabberd-26.09`, exit 127 |

Both setups now begin with `rm -rf "$ROOT" "$PREFIX/debs"`. What a far side
keeps between runs - accounts, archives, certificates - lives beside `$ROOT`,
not in it.

**This undid D146's measurement.** D146 says the WSL Prosody was set up again
after `apt-get update` and came out as `u3`, "the same as the nightly", 137 of
137. The setup said `u3`; it ran 13.0.8, left over from D145's upstream run. The
D146 entry carries a note to that effect; D146's commit `0ae7376` says "137 of
137 against Prosody u3" in its message, and stays as published, for the reason
D141 gave. The nightly was never affected: its
containers start empty, one branch each.

#### 3. Mnesia does not go backwards

With the right launcher, ejabberd 24.12 still would not start after 26.09 had
run: the spool is its Mnesia database, written by the newer version, and the
older one stops at the first table it creates (*"ejabberd_auth_mnesia,
passwd"*). Nothing in it is needed across a change of version - the setup
registers the accounts again on every run - so the spool now carries the
version that wrote it (`spool/.written-by`) and is emptied, once the old node is
down, when the version changes. A spool from before has no note and is emptied
once.

#### What it measured

What runs, read from the far side itself and not from the setup's own line:

| run | Prosody | ejabberd |
|---|---|---|
| upstream | 13.0.8 | 26.9.0, exit 0 |
| Debian, after upstream | 13.0.1 (`u3`, the advisory's `muc_mam_allow_unjoined_queries` present) | 24.12-3+deb13u2, exit 0 |
| Debian, three more times back to back | the same | the same, exit 0 each |

The suite against Debian's Prosody `u3` and ejabberd 24.12 - this time measured
against what the nightly measures: **137 of 137**, the archive round reporting
*"Prosody keeps an open room's archive from somebody who has not joined it"*.

### D148. Which certificate D141 could not dispose, and why ✅ — a cache in Hermod

D141 found that disposing `_ca` and `_ourCert` in the teardown of
`AForeignPeerFederationTests` turned the four inbound federation rounds red, and
suppressed NUnit1032 for both - with the note that which of the two did the
damage was unmeasured. Since D143 those rounds run in WSL, so it could be
measured without a nightly.

#### Which one

WSL, Debian's Prosody `u3` and ejabberd 24.12, Hermod `de34e4e5`, each variant
built `--no-incremental`, the ten federation rounds:

| disposed in the teardown | result |
|---|---|
| nothing (as since D141) | 10 of 10 |
| both (as in `703b730`) | **6 of 10** - the same four as in D141 |
| `_ca` only | 10 of 10 |
| `_ourCert` only | **6 of 10** - the same four |

`_ourCert`. The message is not D141's word for word - *"Unable to connect to the
remote server"* now, where it was *"unexpected EOF"* - but it is the same four
rounds and the same direction: our own client to our own server.

#### Why: the next round, not this one

Every round loads its certificate anew in `BuildUp`, so a disposal in the
teardown should not reach the next round at all. It does, and only for the
same certificate:

| `ProsodyDialsUsAndTheAnswerArrives`, with `_ourCert` disposed | result |
|---|---|
| alone | green |
| after `DialbackCarriesBothDirections` - also `reachable`, also `localhost.pfx` | **red** |
| after `APingOverABidirectionalStream` - `jabber.test.pfx` | green |

The four red rounds are exactly the `reachable` ones after the first. The
reason is in Hermod, `TCPConnection.GetOrCreateCertificateContext`: a **static**
`ConcurrentDictionary<String, SslStreamCertificateContext>`, keyed by the
thumbprint, built from whichever `X509Certificate2` came first. The second round
loads `localhost.pfx` again, gets the same thumbprint, and is handed the first
round's context - with the first round's certificate inside it, disposed in the
first round's teardown. Its comment says *"Thumbprint als Key -> keine starke
Referenz auf Cert"*; the context holds one all the same.

So the certificate may not be disposed while the process lives - not by this
fixture, not by anybody who handed it to a Hermod server first. D141's
reasoning ("not this fixture's to dispose while anything still holds it") was
right in its conclusion and named the wrong holder: not the server or the
closure of this round, but a cache that outlives them all.

#### What changed here

- `_ca` is disposed in the teardown again, and the `#pragma` for NUnit1032
  covers `_ourCert` alone. The pragma now reaches one declaration, which is
  D141's argument for a pragma carried one step further.
- Both comments say what was measured and where the holder is, instead of the
  hypothesis and the note that only a nightly could judge it.

Built `--no-incremental` on Windows and in WSL: 0 errors, no NUnit1032. The
suite in WSL: 137 of 137.

#### Not changed here: Hermod

The cache is Hermod's, and it is more than a test's problem: any process that
disposes a server certificate and loads the same one again - a server stopped
and started in-process, a certificate reloaded from disk unchanged - hands the
new server a context without a key. Ways out would be a context that holds its
own copy of the certificate, or one keyed by the instance rather than the
thumbprint, or an eviction when a server stops. That is a change to Hermod and
a decision for whoever owns it, not one this suite makes by itself.

Filed as [Vanaheimr/Hermod#463](https://github.com/Vanaheimr/Hermod/issues/463), with the
measurement and the three ways out; the smallest is a context built from a copy
the cache owns. Once that is in, `_ourCert` can be disposed like `_ca` and the
pragma goes.

### D149. Eighteen red nights, and four causes one behind the other ✅

From 10 to 27 Dec every nightly of this suite, of Ratatoskr and of XMPPConsole
was red, and eight of XMPPWebApp's eighteen. None of the four repositories had changed.
Nobody had looked, which is a finding of its own and not repaired here.

#### What it was

| | where | what helped |
|---|---|---|
| Hermod asks for `Microsoft.Extensions.Logging` 11.0.1, the four named 11.0.0 - NU1605, before the first test | every lane at master | 11.0.1 |
| Styx references `MetrologicalCBOR.NET` as a sibling since 20 Dec | the same lanes, hidden behind the first | a further submodule here and in both applications, a further checkout in Ratatoskr |
| `CBORMap` moved there, and Hermod writes `SameSite=Strict` instead of `strict` | tests of XMPPWebApp, hidden behind the second | a `using`, and a comparison that ignores case as the attribute does |
| ejabberd 26.12, released on 22 Dec, ends every WebSocket stream in a `badarg` | the upstream lane, 52 of 137 | an `ejabberd_c2s` listener in the setup |

**The last one is ejabberd's, not ours.** Its WebSocket handler takes the stanza
limits from the first `ejabberd_c2s` listener and hands them to the XML parser.
Without such a listener - this setup had none, since nobody here dials it -
`ejabberd_c2s_config:get_c2s_limits/0` answers `[]`, the limits become
`{undefined, undefined}`, and `fxml_stream:parse_element/2` refuses them. Read
in the 26.12 source and in the lane's peer log, reproduced with a configuration
of ten lines, and filed as
[processone/ejabberd#4723](https://github.com/processone/ejabberd/issues/4723).
Once that is fixed the listener in the setup does no harm and is no longer
needed.

#### What the compiler had said all along

Ratatoskr built with 18 warnings, XMPPWebApp's tests with one more. There are
none now, and no pragma took any of them away. One was a fault: a room presence
without an `<item/>` ended in a `NullReferenceException`, because
`info?.Item with { ... } ?? ...` copies first and falls back second. Two rounds
in `MultiUserChatTests` were red before the change and are green after it.

`S2SStream.AbortAsync` was called without `await` in nine places. The compiler
named seven; the other two stood behind a `?.`, where it says nothing.

#### Two tests that asked too early

- `ARevokedSession_StopsReceivingEvents` (XMPPWebApp) was the only red test of
  the pinned lane in the ten red nights looked at. It counted events and read
  the number before it sent the sign-out. It now opens a conversation after the
  sign-out and asks whether *that* one arrived. 21 of 21, and red both with the
  gate removed and with the gate asked after the write.
- `TheStreamEndsWithInternalServerError` (Ratatoskr) looked for the `<close/>`
  once the server had closed, not once the client had read it. Red once, with
  eight parts of the suite side by side; it waits for it now.

#### Measured

Hermod `48b0e6c2`, Styx `60fc2215`, MetrologicalCBOR.NET `82cc7c10`:

| | |
|---|---|
| this suite in WSL, Debian's Prosody 13.0.1 `u3` and ejabberd 24.12 | 137 of 137 |
| the same, Prosody 13.0.9 and ejabberd 26.12 from upstream | 137 of 137 |
| Ratatoskr, 1451 tests | Windows 1448 and 3 skipped, Debian 1450 and 1 |
| XMPPConsole | 29 of 29 |
| XMPPWebApp, 263 tests, on Windows | 258 and 5 skipped |

#### Also

Both READMEs denied what D121 and D125 had built and what rotates the signed
prekey since; XMPPWebApp's spoke of a licence without the file being there, and
its seven npm advisories, all in build tools, are gone.

### D150. The archive that kept nothing had kept it ✅ — and D118 weakened the test that knew

`AnArchiveOfOnesOwnKeepsWhatWasSaid` said a message and demanded to find it in
the account's own archive. It was red in D118, and D118 turned it into
`AnArchiveOfOnesOwnAnswers`, for which an empty page is an answer. The reason
given was policy: Prosody by default keeps only what was exchanged with somebody
in the roster.

That was assumed and not looked up, and it is not so.

#### What it was

- **Prosody's default is to keep everything**: `default_archive_policy` is
  `"always"` unless somebody says otherwise (`mamprefs.lib.lua`, 13.0.1).
- **Prosody sends the results of one's own archive without a `from`.** The query
  carries no `to`, and `mod_mam` answers with the addresses turned round. RFC
  6120, section 8.1.2.1, reads a stanza without a `from` as coming from the
  account itself.
- **This client discarded every message without a `from`**, before the archive
  saw it. Ratatoskr `e4fc183` reads it as the RFC does. It was found from the
  web app, by reading Prosody's source; no test here could have said it.

Both applications have asked that archive since D118, and with Prosody neither
can have got anything out of it.

#### What changed here

The test demands the message again, under its old name, and in both archives:
the sender's and the recipient's are stored on different occasions.

| the strict test | Prosody 13.0.1 | ejabberd 24.12 |
|---|---|---|
| Ratatoskr `ac77e13`, before the change | **red**: 0 found among 0 handed over | green |
| Ratatoskr `e4fc183` | green | green |

ejabberd names the account in `from` and was never affected. D118 noted that it
had not delivered the message at all; that did not happen again, and why it did
then is not known.

The Prosody setup said `archive_policy = true`. There is no such option, Prosody
says nothing about it, and the archive kept everything because that is the
default. It says `default_archive_policy = "always"` now, since a test relies
on it.

#### Measured

Hermod `92e3643d`, Styx `60fc2215`, Ratatoskr `3480dcb`, XMPPConsole `f8582ae`,
in WSL:

| | |
|---|---|
| Debian's Prosody 13.0.1 `u3` and ejabberd 24.12 | 137 of 137 |
| Prosody 13.0.9 and ejabberd 26.12 from upstream | 137 of 137 |

#### What to keep

A red test was explained by the far side's policy, and the explanation was
plausible enough that nobody opened the file that would have refuted it. **A
test is not weakened on an assumption about somebody else's default.** The
default is one `grep` away.

### D151. What was sent encrypted to somebody away ✅ — and a key exchange said only once

Ratatoskr `3480dcb` reads what was sent encrypted while nobody was connected:
`UseOmemo` takes the keys in hand before connecting. Nothing had asked that of a
foreign server. `WhatWasSentEncryptedToSomebodyAwayIsReadOnTheirReturn` does,
against both: Bob publishes his keys and goes, Alice writes to him for the first
time, Bob comes back with the keys from the file.

#### What it says

| | Prosody | ejabberd |
|---|---|---|
| keys in hand before connecting | both messages read | both messages read |
| keys taken in hand once connected | **red**: 0 of 2 | **red**: 0 of 2 |
| the setup without `mod_offline` | not asked, it is loaded by default | **red**: 0 of 2 |

It also asks that the spent prekey is gone from the bundle and replaced, that
the messages carry the stamp of XEP-0203, and that Bob can answer.

**The ejabberd setup kept nothing for anybody away** until now; `mod_offline` is
in it since. The rounds that were there before are unaffected.

#### The first version of the round was wrong

Green against Debian's servers, then red in the full run against ejabberd 26.12,
then green five times by itself. ejabberd's log had it: Bob's presence was
handled at 11:33:50.332, and Alice's first message was put aside at 50.358. It
came out at his next login, eleven seconds later and in another round. Alice
had only written the message; nothing said that the server was done with it. She
now sends a ping after the two messages and waits for the answer.

#### What that red run showed besides, and what is open

Alice's second message did arrive, and Bob could not read it: it carried no key
exchange. XEP-0384, section 4.3, has the exchange sent **with every message until
the recipient answers**, precisely because the first may be lost or late.
Measured with two managers in one process:

- **Ratatoskr sends it with the first message only.** If that one is lost, every
  further one is unreadable until the recipient writes.
- **Ratatoskr does not understand it repeated.** A key exchange for a session
  that already stands is to be recognised by its ephemeral key, and only the
  message in it decrypted. Ratatoskr builds the session anew, does not find the
  spent prekey, and the message is lost. So of two messages in a row from a
  client that follows the section, the second cannot be read. python-omemo is
  such a client, and the oracle's rounds do not ask this.

Both are faults of the client, not of a server, and not repaired here.

#### Measured

The same pins as D150, in WSL:

| | |
|---|---|
| Debian's Prosody 13.0.1 `u3` and ejabberd 24.12 | 139 of 139 |
| Prosody 13.0.9 and ejabberd 26.12 from upstream | 139 of 139 |

### D152. The key exchange goes along until somebody answers ✅ — and two more ways to lose a first message

D151 left two faults of the client open, and both are repaired in Ratatoskr
`de6e5c7`:

- **Sending.** The key exchange goes out with every message until something has
  come back in that session. An answer is whatever can be read there, an empty
  message included.
- **Receiving.** A key exchange with the one-time key of the session that is
  there belongs to that session, and only the message inside it is read.
  Anything else begins a new one, as before.

Both need to remember what the session came out of, across a restart too, so the
stored session has a third field, `Origin`. A file from before has none. Its
sessions are recognised by whether the message can be read in them, so a sender
who has been repeating all along is readable after the update.

**A third fault came to light on the way.** A message without a payload was
taken for a key exchange without looking. The empty answer python-omemo sends to
a key exchange is not one, so it threw, and it would never have ended the
repetition.

#### Asked of the library that decides it

The oracle's rounds worked on python-omemo's backend, where the test says
whether a message is the first of a session. That is why none of them could find
this. The new `client` mode runs the library's own `SessionManager`, which
decides for itself when an exchange goes along again, which session an incoming
one belongs to, and that it is owed an empty answer.

| | Ratatoskr before | now |
|---|---|---|
| python-omemo writes twice before we answer | **red**: the second is unreadable | both read |
| we write twice, the first arrives late, its empty answer ends the repetition | **red**: no key exchange in the second | both read, the third goes without |

In Ratatoskr seven tests of its own, by mutation: five go red when nothing is
repeated, six when nothing repeated is recognised.

#### Found while reading, measured, and open

Neither is new; Ratatoskr `211d7a4` does the same.

- **Two people writing to each other for the first time at the same moment lose
  the conversation.** Both first messages arrive. Each side then takes over the
  session the other one began, both write in one the other has given up, and
  nothing is readable from there on, in either direction. The oracle's round for
  this case (D112) asks for the first two messages and stops there.
- **Two senders beginning with the same absent device collide.**
  `X3DH.Initiate` takes the first prekey of the bundle, so both take the same
  one, and whoever is read second cannot be read at all. python-omemo draws one
  at random.

Section 6 also recommends answering a key exchange with an empty message.
Ratatoskr does not; the first reply somebody writes does the same, later.

#### Measured

Ratatoskr `de6e5c7`, the other pins as in D150:

| | |
|---|---|
| Ratatoskr on Windows | 1467 passed, 3 skipped |
| Ratatoskr on Debian 13 | 1469 passed, 1 skipped |
| this suite in WSL, Debian's Prosody 13.0.1 `u3` and ejabberd 24.12 | 141 of 141 |

### D153. Two who begin at the same moment go on reading each other ✅ — and the prekey is drawn at random

The two faults D152 left open, repaired in Ratatoskr `e54f8b8`.

**First messages that cross.** The specification has a key exchange replace the
session that is there (§5.6), and that is what happened, on both sides at once:
each threw away the session the other had just taken over. It still replaces it
for writing. The replaced one is kept for reading, three of them at most, and
comes to the front again as soon as a message can be read in it.

| who is on the other side | what brings the two together |
|---|---|
| a client that keeps the replaced session too | the first message that answers another |
| a client that keeps one session, python-omemo for example | its next message, which comes in the session it kept |

python-omemo sends that next message by itself: the empty answer to our key
exchange. Until it is here we write in a session it has dropped, and what we
write in that moment is lost. The gap is one round trip, and it is in the README.

*Considered and not done:* staying in one's own session until it is answered.
That closes the gap. But a session nobody has answered is often one the other
side could not read, and whoever then begins a new one to say so would be
answered in the unreadable one.

**Two senders, one absent device.** `X3DH.Initiate` draws the prekey at random,
as §5.4 asks. Two senders still meet once in a hundred times. Section 6 suggests
keeping a spent prekey until everything put aside has been read, which would
close that too. It is not done.

#### Asked

`BothSidesOpeningAtOnceCanGoOnTalking` lets a session of python-omemo's own
`SessionManager` and one of ours cross, and then talks for three rounds. The
round from D112 asks for the first two messages and stops where the fault
begins. With Ratatoskr `c587871` the new one is **red**: python-omemo cannot read
what we write next.

In Ratatoskr seven tests of its own, by mutation:

| | red |
|---|---|
| nothing replaced is kept | six |
| it is kept and never comes to the front | two |
| the first prekey is taken again | one |

#### Measured

The other pins as in D150. Ratatoskr's moves past `4f7eb84` as well, which is
about logins and reconnecting and not about OMEMO:

| | |
|---|---|
| Ratatoskr on Windows | 1481 passed, 3 skipped — one of them on the second attempt |
| Ratatoskr on Debian 13 | 1483 passed, 1 skipped |
| this suite in WSL, Debian's Prosody 13.0.1 `u3` and ejabberd 24.12 | 142 of 142 |

The second attempt was `TwoServersFindEachOtherThroughDnsAlone`. It asks for a
free port, lets go of it and takes it again, and with three parts of the suite
running side by side something else was quicker. Alone it passed three times out
of three. The gap is in the test and was there before.

### D154. The pins catch up, and the certificate can be disposed ✅ — TOTP.NET is the seventh submodule

[Vanaheimr/Hermod#463](https://github.com/Vanaheimr/Hermod/issues/463), filed
with D148, is closed by Hermod `56a1cddd`: a TLS context has a certificate of
its own, another reference to the same handle, and no longer the caller's.

So the exception from D141 is gone. `AForeignPeerFederationTests` disposes
`_ourCert` in the teardown like `_ca`, and the `#pragma` for NUnit1032 with its
two comments went with it.

| library | from | to |
|---|---|---|
| Hermod | `92e3643d` | `d1afb772` |
| Styx | `60fc2215` | `912fe0bb` |
| MetrologicalCBOR.NET | `82cc7c1` | `02d0f14` |
| TOTP.NET | — | `39e9f25` |
| XMPPConsole | `f8582ae` | `48d3673` |
| XMPPWebApp | `3f85e94` | `9edb622` |

Ratatoskr stays at `e54f8b8`, which is its tip.

**TOTP.NET** is here because Hermod is: since `8f6fab38` Hermod.csproj references
it as a sibling and does not build without it. The nightly's lane at master had
cloned it by hand since 28 Dec. It is a submodule now, the lane moves it
along with the others, and those lines are gone.

#### Is it the fix that holds it up?

WSL, the ten federation rounds, both with `_ourCert` disposed. The second row
has the one line of the fix taken back in Hermod:

| Hermod | result |
|---|---|
| `d1afb772` | 10 of 10, five times |
| `d1afb772` without the copy | 6 of 10, twice — the four of D148 |

Without the copy there was a run before those two with a fifth red one,
`APingOverABidirectionalStream`, which ran into its time limit while another
suite kept the machine busy. It did not come again, and never with the fix.

#### Measured

| | Debian 13 (WSL) | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 142 of 142 | 136 passed, 6 skipped |
| Ratatoskr | 1483 passed, 1 skipped | 1481 passed, 3 skipped |
| XMPPConsole | — | 83 passed |
| XMPPWebApp | — | 281 passed, 5 skipped |
| TOTP.NET | — | 202 passed, 1 skipped |

The solution builds on Windows without a warning.

XMPPConsole's own CI is red at `48d3673`, on Windows only:
`ASecondConsole_LeavesTheKeysAlone` passes and then cannot delete its folder,
because Windows still holds the lock file in it. That is the test tidying up and
not the console, and here it was green.

*Repaired in XMPPConsole `8796e82`, and the pin moved there:* the tests ask for
the directory again for up to ten seconds, and what is still held then fails
them as before. Twenty runs did not bring the fault back, so the lock file was
held on purpose: the same `IOException` without the change, green with it. Its
CI is green again on both platforms.

### D155. A room that stops naming people is no longer encrypted in ✅ — and the DNS tests keep their ports

A room can stop showing real addresses while people are in it. Ratatoskr looked
for that notice under status 322 instead of 173 and missed it. Whoever was in
the room went on seeing a lock, and a moderator, who still sees every address,
went on encrypting to people who could no longer say who wrote it. Repaired in
Ratatoskr `45c7794`.

Its own test there takes the number from the same hand as the code. Round 29 in
`AForeignPeerRoomTests` asks the services: Alice makes the room non-anonymous,
both can encrypt, she takes the setting back, and her next encrypted line has to
be refused although she still sees who Bob is. Whoever joins afterwards sees no
address. Prosody 13.0.1 and ejabberd 24.12 both send 173.

#### The DNS tests

`TwoServersFindEachOtherThroughDnsAlone` failed once in D153, because it looked
for a free port, let go of it and took it again. `DnsS2SAddressResolverTests`
did the same. Since Ratatoskr `a3dd00c` the servers take a free port themselves,
and the zone is filled with the ports they got.

`WebSocketServerLinks` still looks for its free port the old way. That is the
library and not a test. Nothing has failed over it so far that is written down
here, and it is left as it is.

#### Would they notice?

Both taken back together, on Debian 13:

| taken back | result |
|---|---|
| Ratatoskr reads 322 instead of 173 | round 29 red against both servers, the other 60 room tests green |
| the ports looked for beforehand | 9 of 55 runs red with "Address already in use", none of 55 with the change |

The second was asked in a network namespace with 401 ports, where a program
keeps taking and releasing them.

#### The pins

| library | from | to |
|---|---|---|
| Hermod | `d1afb772` | `909a4271` |
| Styx | `912fe0bb` | `a47587d9` |
| MetrologicalCBOR.NET | `02d0f14` | `9ba4418` |
| TOTP.NET | `39e9f25` | `e22aef5` |
| Ratatoskr | `e54f8b8` | `a3dd00c` |
| XMPPConsole | `8796e82` | `8b7c90f` |
| XMPPWebApp | `9edb622` | `d9683a8` |

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 144 of 144 | 138 passed, 6 skipped |
| Ratatoskr | 1486 passed, 1 skipped | 1484 passed, 3 skipped |
| XMPPConsole | — | 134 passed |
| XMPPWebApp | — | 281 passed, 5 skipped |
| TOTP.NET | — | 207 passed, 1 skipped |

Debian is WSL, and Ratatoskr on Windows is its own CI, against Hermod's master.
The solution builds on Windows without a warning.

### D156. `WebSocketServerLinks` keeps the port it was given ✅ — and the pins catch up

D155 left one place that looked for a free port, let go of it and took it again,
and this one was the library: anything could take the port in between, and the
server then failed to start. Since Ratatoskr `883ebd6` port 0 goes to the
listener, and `Port` is read off afterwards. `TcpServerLinks` has always done it
that way.

#### Would they notice?

Asked as in D155, in a network namespace with 401 ports, where a program keeps
taking and releasing them. The WebSocket federation tests, on Debian 13:

| ports held by others | before | with the change |
|---|---|---|
| 60 | 5 of 88 red | none of 88 |
| 250 | 23 of 55 red | 3 of 55 red |

The three that are left are not the same fault. Hermod needs a number that is
free on IPv6 and IPv4 alike and gives up after 16 tries, and with that many
ports taken 16 are not always enough. One of the three hit `XMPPServer`, which
never looked for its port beforehand. It takes a machine that has nearly run out
of ports, and it is left as it is.

#### The pins

| library | from | to |
|---|---|---|
| Hermod | `909a4271` | `5750723f` |
| Styx | `a47587d9` | `677bee7a` |
| MetrologicalCBOR.NET | `9ba4418` | `90f892f` |
| TOTP.NET | `e22aef5` | unchanged |
| Ratatoskr | `a3dd00c` | `9645971` |
| XMPPConsole | `8b7c90f` | `4099974` |
| XMPPWebApp | `d9683a8` | `d554448` |

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 144 of 144 | 138 passed, 6 skipped |
| Ratatoskr | 1486 passed, 1 skipped | its own CI |
| XMPPConsole | — | 150 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The solution builds on Windows without a warning.

### D157. A red nightly says so ✅

Every scheduled nightly from 3 to 27 December 2026 was red, twenty-five of
them, and nobody was told: a badge had changed its colour. The nightly now has a
fourth job. When the pinned lane or the one at master is anything but green, it
opens an issue with the lanes, the step each of them stopped in and the failed
tests or compiler errors. While that issue is open, further red runs are added
to it as comments.

Three things were decided on the way:

- **The upstream lane never causes an issue.** It is informational (D138) and
  goes red when somebody else changes something. It is named in the report when
  another lane caused one.
- **The job runs on green nights too** and then reports nothing. A step that
  runs only on red is tried out for the first time on the day it is needed.
- **It never closes an issue.** One green night does not say that the reason is
  found. Whoever closes it has looked, and the next red run opens a new one.

What decides are the results the workflow hands over. The steps and tests are
looked up beside them, and if GitHub does not give them out, the report goes out
without. If the look-up of the open issue fails, the job fails: going on would
open a second issue beside the first.

#### Would it report?

`tools/nightly/report.sh` was run by hand, with everything that writes to GitHub
replaced by a print-out:

| situation | result |
|---|---|
| all lanes green | nothing |
| only the upstream lane red | nothing |
| the red run of 27 December, no issue open | a new issue, with the `NU1605` that broke the build |
| red, an issue open, GitHub gives no details | a comment on that issue, naming the lane |
| red, and the issues cannot be listed | the job fails, nothing is written |

Not tried is the writing itself with the token of the workflow. That needs a
night that is really red.

### D158. The pins catch up ✅

| library | from | to |
|---|---|---|
| Hermod | `5750723f` | `2da79c7d` |
| XMPPConsole | `4099974` | `af9410c` |
| XMPPWebApp | `d554448` | `e9fb519` |

Styx, MetrologicalCBOR.NET, TOTP.NET and Ratatoskr were at their newest already.
Hermod brings a cookie jar for HTTP clients, a repair in how HTTP/2 sends octets
beyond US-ASCII, and an audit of what an SSH session does over SFTP. None of it
is something this suite or Ratatoskr uses.

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 144 of 144 | 138 passed, 6 skipped |
| Ratatoskr | 1486 passed, 1 skipped | not run |
| XMPPConsole | — | 150 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The solution builds on Windows without a warning. Hermod's own CI
is green at that revision.

### D159. Guessing passwords costs time ✅ — and PLAIN no longer tells who exists

Two gaps stood in the README since D50, and looking at them brought up a third.
All three are closed since Ratatoskr `981b8af`.

- **Whoever reconnected began at zero.** Five wrong passwords end a stream, and
  nothing kept anybody from opening the next. Now an address has thirty within
  five minutes. After that every login from it gets `<temporary-auth-failure/>`
  before the password is looked at, the right one included.
- **PLAIN answered faster for a name that does not exist.** PBKDF2 was computed
  for a real account only. Now it is computed for the made-up credentials too.
- **The iteration count gave the account away, over SCRAM as well.** The made-up
  credentials always claimed 4096, and it stands openly in the challenge. Whoever
  derived their accounts with more, as the documentation advises, had a server
  that sorted names for everybody who asked. Now an unknown name claims what most
  accounts have.

#### Decided on the way

- **Per address, not per account.** A counter on the account is a lock that a
  stranger can turn. For IPv6 the /64 counts, because one connection owns all of
  it.
- **A successful login does not set the count back.** One account of one's own
  would otherwise be enough to go on guessing at the others.
- **This machine itself is not counted.** Behind a reverse proxy on the same host
  every client looks like that, and one guesser would shut everybody out. The
  price is that there is no limit per address behind a proxy until
  `AddressOfClient` says who is asking.

What remains: where accounts differ in their iteration count, one with an unusual
count is recognisable, and one with key material for SHA-1 only is by the time
PLAIN takes.

#### A quotation that does not exist

D50 corrected a wrong source and put another in its place. "Not reveal whether or
not an account exists at a server when an entity attempts to authenticate" is not
in RFC 6120, neither in §13.11 nor elsewhere. What asks for this is **§6.5.10**: "no
differentiation is made between incorrect credentials and a nonexistent
username". §13.11 is about error stanzas, and names the timing. It does not
mention rate limiting either, as the README said; the limit on retries is in
§6.4.5. The comments and both READMEs name the right sections now. The README
also still said that the made-up salts change with a restart, which a store that
keeps the key had ended.

#### Would they notice?

Fifteen faults put in one at a time, on Debian: all fifteen turn a test red. In
the first round two did not. One test was too weak and was sharpened, and one
guarded line could never have an effect and is gone.

How long PLAIN takes is measured without comparing two durations, which was the
objection in D50. An account claims three million rounds, and the refusal of an
unknown name has to take more than a tenth of a second. A slow machine only makes
that longer.

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| Ratatoskr, 16 tests more | 1502 passed, 1 skipped | 1500 passed, 3 skipped |
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 144 of 144 | 138 passed, 6 skipped |
| XMPPConsole | — | 150 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The numbers of this suite do not change: no foreign server is
needed to check any of this, so the tests are in Ratatoskr.

### D160. A file that no server on the way can read ✅ — asked of real servers

Since D121 the upload service cannot read an encrypted file. But the key travels
on the address, the address in a message, and that message went in the clear
through the server the upload service belongs to. Ratatoskr `ee8e0ee` puts the
address into an OMEMO message, to one person and into a room. XMPPConsole uses it
since `54a670a` and said of itself that it had not been run against a real server.

#### What is asked

Three rounds against each service, and none of them stops at "Bob can read it":

- **To one person.** Bob gets a file and not a line of text, and reads it. Then
  every message on both streams is looked through, and what both accounts find in
  their own archives: no key, no address, and no word that there is a file.
- **In a room.** The same, and Carol comes in afterwards and asks the room's
  archive. She finds the line and no key in it.
- **To somebody without OMEMO.** Carol has never published a device. How a server
  says so is its own choice, and either service is understood: she is told
  nothing, and nothing goes out in the clear instead.

All six were green the first time they ran, and five times more under load.

#### Would they notice?

Six faults put into Ratatoskr one at a time, on Debian. Each turns exactly the
rounds red that it concerns, against both services:

| fault | red |
|---|---|
| the address beside the envelope as well, to one person | the first round |
| the same in a room | the second |
| in the clear when there is no OMEMO | the third |
| the decrypted message does not say it is about a file | the first two |
| the address without the key beside the envelope | the first two |
| no `<store/>` hint (XEP-0334) | the first two |

The last one is a finding about the servers. **Without the hint neither Prosody
13.0.1 nor ejabberd 24.12 archives an encrypted message**, to a person or in a
room.

The first attempt had a fault of its own. After the first of these the first round
stayed red through the next two, which do not concern it: it had found what the
earlier run left in the archive. It judges only its own message now, and looks
everywhere only for what belongs to this one file.

#### The pins

| library | from | to |
|---|---|---|
| Hermod | `2da79c7d` | `c7919e36` |
| Ratatoskr | `981b8af` | `ee8e0ee` |
| XMPPConsole | `af9410c` | `54a670a` |
| XMPPWebApp | `e9fb519` | `1984d27` |

Styx, MetrologicalCBOR.NET and TOTP.NET were at their newest already. Hermod has
newer commits, whose CI was still running.

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 150 of 150 | 144 passed, 6 skipped |
| Ratatoskr | 1514 passed, 1 skipped | 1512 passed, 3 skipped |
| XMPPConsole | — | 157 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The solution builds on Windows without a warning.

### D161. Somebody who only reads answers all the same ✅ — the empty message of OMEMO

D152 had noted that Ratatoskr does not answer a key exchange by itself. Reading
section 6 of XEP-0384 again for it turned up a second place, and that one is a
MUST: the first message with a counter of 53 or more under one ratchet key is
answered with a **heartbeat**. Both are the same thing on the wire, a message
that carries nothing but the ratchet, and Ratatoskr wrote neither.

| who only reads | before | now |
|---|---|---|
| a key exchange came in | the other side repeats it with every message, for good | answered once per session |
| 53 messages came in under one key | everything goes on hanging on that key | one heartbeat, and the counter begins again |

#### What was decided

- **It is never a key exchange itself**, because it is written in the session that
  has just been read. Two clients answering each other cannot go on for ever.
- **Once per session and once per ratchet key**, not once per message. Whoever
  wrote ten messages to somebody away is told once. python-omemo answers every
  repeated exchange.
- **Only after the envelope has been checked.** Whoever passes somebody else's
  message on as their own is not told that anybody was there to refuse it.
- **A device nobody has decided about gets one** (section 8), one that was
  expressly refused does not.
- No receipt, no marker, no chat state. With a `<store/>` hint, as D160 has shown
  it to be needed.

#### Asked of others

Three rounds against python-omemo's own `SessionManager`: it takes our empty
message for an answer, our heartbeat begins its counter again, and its heartbeat
ours. The round about somebody away (D151) goes on now on Prosody and ejabberd:
Bob comes back and reads, says nothing, and Alice's third message goes without the
key exchange.

#### Would they notice?

Twelve faults on Debian, one at a time. **One got through at first**: the session
was not stored after the empty message was written, so the next message used the
same key again. Every test let Alice write before Bob did, and that begins a new
chain and hides it. Now Bob writes right behind his empty message, in the tests of
Ratatoskr and against python-omemo, and all twelve are caught.

A test of Ratatoskr was wrong and is repaired: `TheOwnOtherDevice_ReadsAlong` took
the first encrypted message it came across, and that is Bob's answer now.

#### Open

A message for which there is no session is reported and not repaired. Section 6
recommends to begin one and to say so with an empty message.

#### Measured

Ratatoskr moves from `ee8e0ee`, past `2e7eb4e` (several devices of one person on
Prosody), to the revision pinned with this entry. The other pins as in D160.

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |
| Ratatoskr | 1526 passed, 1 skipped | 1524 passed, 3 skipped |
| XMPPConsole | — | 157 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The solution builds on Windows without a warning. The nightly
[53049403143](https://github.com/Vanaheimr/XMPPConformanceTests/actions/runs/53049403143)
had D160 before that: 150 of 150 in all three lanes.

### D162. A subscription request arrives once ✅ — and a test that failed once in fifteen runs was right

`ARepeatedRequest_IsAnsweredByTheServer` in Ratatoskr was red now and then on a
busy machine: Bob had been asked twice. The test was not at fault.

#### What was wrong

A request is kept until it is answered, and given to every resource as soon as it
becomes available (RFC 6121, section 3.1.3). On its arrival it was also sent to
every **connection** of the account, and not only to those that are available. So
a client that was connected and had not sent its presence yet got it at once, and
again with its presence. That is every client for a moment while it signs on.

There was a second, narrower gap. Between keeping a request and sending it, a
resource could become available and find it among those kept.

#### What changed

Ratatoskr numbers the requests of an account. A resource that becomes available is
given all that are kept, and the last number is noted down on it in the same step.
A new request goes to the resources that have such a note with a lower number. The
others get it with their presence or have it already. The note goes with the
sign-off, and a resumed stream takes it along.

#### How it was shown

Running the old delivery again and again showed nothing: 36 runs under load, all
green. So the server was made to take 300 ms longer over Bob's presence:

| `ARepeatedRequest_IsAnsweredByTheServer` | |
|---|---|
| as it was before | **red**, three times out of three, with two requests for one |
| now | green, three times out of three |

Three tests in Ratatoskr no longer need luck for it, and each of four faults put in
on purpose turns at least one of them red: a resource that is still signing on, a
request that is kept and not yet sent while the presence arrives, and a resumed
stream, which would otherwise hear of no request at all.

#### Measured

Ratatoskr moves from `01b4bf7` to the revision pinned with this entry, the other
pins are those of D161.

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |
| Ratatoskr | 1529 passed, 1 skipped | 1527 passed, 3 skipped |
| XMPPConsole | — | 157 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The solution builds on Windows without a warning.

### D163. Hermod catches up ✅

Hermod moves from `c7919e36` to `f9e65e71`, its newest commit, with its CI green on
it. The other pins are those of D162.

Most of it is mail and SSH. What touches this stack is small: the WebSocket client
can insist on a subprotocol (`RequireSubprotocol`) and says why it ends a
connection over it. Ratatoskr's server is built on Hermod's WebSocket server and
not affected. Its client uses the one of .NET.

#### Found on the way: the local Prosody gets slower with every run

The Prosody part of this suite took one minute on Debian at D161 and more than
three since. None of the libraries is the cause. The accounts are kept between runs,
and every run switches OMEMO on with new keys: `alice` had 221 devices by now and
`bob` 173. Every encrypted message is encrypted to one's own other devices as well.
Since Ratatoskr `2e7eb4e` Prosody keeps the bundles of all of them, so there is a
session to be built for each where there used to be nothing to build one with.

A fresh server does not have this, and the nightly always has one. Both setups keep
the accounts' data when they are repeated. Not changed here.

#### Found while reading, and open

RFC 7395, section 3.1, has a client close the WebSocket when the server has not
chosen `xmpp`. Ratatoskr's client offers `xmpp` and looks nowhere at what was
chosen. Read in the code, not measured.

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |
| Ratatoskr | 1529 passed, 1 skipped | 1527 passed, 3 skipped |
| XMPPConsole | — | 157 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. The solution builds on Windows without a warning.

### D164. A WebSocket that is not one for XMPP is closed ✅

Ratatoskr moves from `eb91acf` to `ae38044`. The other pins are those of D163.

#### What was wrong

D163 left it open, read in the code: RFC 7395, section 3.1, has a client close the
WebSocket when the server has not chosen `xmpp`, and Ratatoskr's client looked
nowhere at what was chosen. Measured now, with a far end that names no subprotocol:
the client sent its `<open/>` to it and after ten seconds reported that no answer
had come. Nobody could tell from that that the address was the wrong one.

An answer that names something nobody offered was refused already, by the
`ClientWebSocket` of .NET. One that names nothing it lets through, because RFC 6455
allows it.

#### What changed

The client closes with 1002 (Protocol Error) before anything of XMPP is sent, waits
three seconds at most for the answer, and the exception names the subprotocol. That
holds for both ways it dials, with and without `DialAddress`.

Eight tests in Ratatoskr, against a far end written for them. Five were red without
the check. Closing with another code turns five red, and looking for the opposite
seven. Taking out the `Abort()` after the three seconds turns none red: .NET aborts
the socket itself when the time is up.

Both real servers choose `xmpp`. Every round of this suite signs in through that
check, so none was added here. The connections between two Ratatoskr servers over
WebSocket use a subprotocol of our own, `xmpp-server`, which RFC 7395 does not
cover. They do not look at the answer either, and that was left as it is.

#### What comes along

Two commits of Ratatoskr that were made meanwhile: `4b46eb7` speaks the older OMEMO
(`eu.siacs.conversations.axolotl`) in one-to-one chats when it is asked for, and
`925a089` recognises it in an archive. They bring their own tests. Nothing here
checks them yet.

#### Found on the way: a run that is broken off makes the next one red

`WhatWasSentEncryptedToSomebodyAwayIsReadOnTheirReturn` was red against Prosody,
with "0 of 2" messages. On `4b46eb7`, without the change described above, it was
red in the same way. A run before it had been killed by a time limit. Bob's connection of that run stayed with Prosody for ten minutes, as
one that may be resumed (XEP-0198), and the two messages went there instead of
being put aside. Once those ten minutes were over the same build was green.

The time limit was hit because of what D163 describes. `alice` has 233 devices on
this Prosody by now and `bob` 183. That one round asks for their bundles twice,
about 700 requests, and took nine minutes on a busy machine. **Before a red OMEMO
round against a local Prosody is believed, see whether a run was broken off in the
ten minutes before it.**

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |
| Ratatoskr | 1568 passed, 1 skipped | 1566 passed, 3 skipped |
| XMPPConsole | — | 157 passed |
| XMPPWebApp | — | 288 passed, 5 skipped |

Debian is WSL. Its Prosody part ran before `925a089` was there, everything else on
`ae38044`. The solution builds on Windows without a warning.

### D165. The Prosody setup removes the OMEMO devices of earlier runs ✅

#### What was wrong

D163 found it and D164 ran into it: the local Prosody keeps its accounts between
runs, every test that uses OMEMO signs in as a new device, and a device list only
ever grows. A client asks for the bundle of every device it encrypts to.
`WhatWasSentEncryptedToSomebodyAwayIsReadOnTheirReturn` took 10 minutes and 29
seconds on Windows today, with nothing else using the far sides. Afterwards
`alice` had 244 devices and `bob` 190.

#### What changed

`tools/prosody/setup.sh` removes two stores before it starts Prosody: the device
lists and the bundles of `urn:xmpp:omemo:2`. Accounts, rosters, archives, avatars
and uploads stay. The older OMEMO is not touched, because nothing here uses it yet.

The setup also waits now until the old Prosody is gone, for 30 seconds at most,
where it used to sleep for one. Otherwise the process that is ending could write
back what was just removed.

The nightly has a fresh server and never had the problem. There the two stores do
not exist, and the setup was tried in an empty directory as well.

**It helps only when the setup is repeated.** Between two setups the lists grow as
before: two Prosody rounds and two runs of the single test left 14 devices for
`alice` and 10 for `bob`.

#### Measured

The same test, the same build, the same machine (Windows, Prosody 13.0.1 `u3`):

| | Duration |
|---|---|
| before the new setup | 10 min 29 s |
| after it, first run | 4 s |
| after it, second run | 9 s |

Rosters, archives and the settings of the PEP nodes had the same checksums before
and after. The account files differ, because the setup sets the passwords anew, as
it always has.

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |

Debian is WSL. The Prosody part took 24 seconds there and a minute and a half on
Windows. The libraries did not change, so their own tests were not run again.

#### Open

ejabberd's setup keeps its data too. The same test takes 19 seconds against it on
Debian, and one against Prosody. Whether old devices are the reason was not looked
into.

### D166. The ejabberd setup removes the OMEMO devices of earlier runs ✅

#### What was wrong

D165 left it open whether ejabberd has what Prosody had. It has: `alice` had 196
devices there and `bob` 138, with 83 and 59 bundles.
`WhatWasSentEncryptedToSomebodyAwayIsReadOnTheirReturn` took 74 and 82 seconds on
Windows.

#### What changed

`tools/ejabberd/setup.sh` deletes the nodes `urn:xmpp:omemo:2:devices` and
`urn:xmpp:omemo:2:bundles` of the three accounts. Not by removing files, as
Prosody's does: ejabberd keeps the items of all nodes in one table, avatars
included. So the owner deletes them over XMPP (XEP-0060, section 8.4), sent with
`ejabberdctl send_stanza` once the server is up. That command needs
`mod_admin_extra`, which is loaded now. It adds commands for `ejabberdctl` and
nothing a client can see.

The command says only that the stanza was sent. The setup therefore reads the table
of the nodes afterwards and warns if one of them is still there. With a wrong node
name in the script it does warn.

Run twice each in an empty directory, it goes through with ejabberd 24.12 and with
26.12, the one of the upstream lane. There were no devices to delete in those runs;
that was measured on 24.12 only.

#### Measured

The same test, the same build, the same machine (Windows, ejabberd 24.12):

| | Duration |
|---|---|
| before the new setup | 82 s, 74 s |
| after it | 25 s, 18 s, 20 s, 7 s, 5 s |

Roster, archive, accounts and the avatar were the same before and after.

**What is left is the machine and not ejabberd.** Its log shows between 0.2 and 6.7
seconds from an accepted connection to the first HTTP request, with nothing changed
in between, while other programs kept the processor at 100 %. A guess that ejabberd
makes new Diffie-Hellman parameters for every connection was wrong: with fixed ones
nothing changed, and they are not in the setup. Prosody took 10 to 14 seconds for
the same test in the same minutes. That also answers the 19 seconds against one in
D165: those two were not measured under the same load.

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |

Debian is WSL. On Windows the first of four ejabberd rounds had one test red, see
below. The libraries did not change, so their own tests were not run again.

#### Found on the way, and open: an avatar round that does not wait

`AStrangerIsNotToldAndTheSamePublishTellsAContact` was red once against ejabberd on
Windows: Bob was not told of the new picture within ten seconds. Three more full
rounds under the same load and eight of the avatar tests alone were green. The log
of the red run was gone by then, so the cause is not known.

One weakness can be read in the logs of the green runs. Alice has to have seen Bob's
presence before she publishes, because that is how the server knows whom to tell.
The test sends both presences and waits for neither, and the gap was as small as
6 ms. Waiting for Bob's presence at Alice would close it. Not changed here.

### D167. The avatar rounds wait until the two have seen each other ✅

D166 left `AStrangerIsNotToldAndTheSamePublishTellsAContact` open, red once against
ejabberd. The avatar rounds sent both presences and went on without knowing whether
either had arrived.

`TwoContactsAsync` now gives both presences a status of this round's own and waits
until each of the two has the other's. The status is needed to tell them from the
presence that connecting sends. All four avatar rounds use it, against both servers.

**A correction to D166.** The 6 ms it names are measured from the second presence,
the one this helper sends. The first one, sent on connecting, had reached Alice at
least 26 ms before she published, in all 53 cases the log held.

**Whether this was the cause is not known.** The round was repeated 150 times
against each server, without the change, and was never red. ejabberd also hands over
the last item of a node when somebody appears, which should make up for a picture
published too early. What the change does is take one way to fail out of the round,
and name it if it happens: with Bob's presence sent without the status, all eight
avatar tests are red with "bob's presence reaching alice".


### D168. Styx and Hermod catch up, NUnit 5.1.0, and the year 2027 ✅

| Submodule | from | to |
|---|---|---|
| Styx | `677bee7a` | `a879f9ae` |
| Hermod | `f9e65e71` | `8d6ca431` |
| Ratatoskr | `ae38044` | `9862957` |
| XMPPConsole | `54a670a` | `9cc6ea8` |
| XMPPWebApp | `1984d27` | `a2f87bb` |

Hermod brings DNS, DNSSEC, SSH and SMTP. Ratatoskr brings three repairs of the
connections between servers: two stanzas sent at once no longer end the connection,
a shutdown leaves none open, and a connection is verified once and not twice.

This suite moves from NUnit 5.0.0 to 5.1.0 and from NUnit.Analyzers 4.15.0 to
4.17.0. The new analysers find nothing here. The copyright notices say 2027.

#### Open: the solution does not build as a whole

`HermodTests` is still at NUnit 5.0.0 and refers to `StyxTests`, which is at 5.1.0.
NuGet refuses that as a downgrade (NU1605), so `XMPPConformanceTests.slnx` cannot be
restored. Hermod's own master has the same fault. The project of this suite does not
refer to either, so it and its CI are not affected. It is over as soon as Hermod
follows and is pinned here.

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |
| Ratatoskr | 1596 passed, 1 skipped | 1594 passed, 3 skipped |
| XMPPConsole | — | 173 passed |
| XMPPWebApp | — | 301 passed, 5 skipped |

Debian is WSL. The tests of Ratatoskr, XMPPConsole and XMPPWebApp ran with NUnit
5.1.0 and NUnit.Analyzers 4.17.0 as well, which their pinned revisions do not have
throughout.

### D169. All seven submodules are at NUnit 5.1.0 and the year 2027, and the solution builds again ✅

| Submodule | from | to |
|---|---|---|
| Styx | `a879f9ae` | `bfea80b5` |
| Hermod | `8d6ca431` | `6a22bd33` |
| TOTP.NET | `e22aef5` | `a75e6da` |
| MetrologicalCBOR.NET | `90f892f` | `e808e12` |
| Ratatoskr | `9862957` | `34aed82` |
| XMPPConsole | `9cc6ea8` | `51fd1ac` |
| XMPPWebApp | `a2f87bb` | `9c5e96a` |

Every test project in the tree is at NUnit 5.1.0 and NUnit.Analyzers 4.17.0 now, and
no copyright notice says 2026 any more. Hermod brings SMTP work besides; in the other
six nothing else changed but the badges in the README of MetrologicalCBOR.NET.

**What D168 left open is closed.** Hermod has followed to NUnit 5.1.0, so NuGet has no
downgrade to refuse, and `XMPPConformanceTests.slnx` restores and builds again.

The build of the solution gives 46 warnings, all of them NUnit1040 in `HermodTests`: a
test with `CancelAfter` that never uses its `CancellationToken` is not stopped by it.
The test projects of this suite, Ratatoskr, XMPPConsole, XMPPWebApp and Styx have none.

#### Measured

| | Debian 13 | Windows |
|---|---|---|
| this suite, Prosody 13.0.1 `u3` and ejabberd 24.12 | 153 of 153 | 147 passed, 6 skipped |
| Ratatoskr | 1596 passed, 1 skipped | 1594 passed, 3 skipped |
| XMPPConsole | — | 173 passed |
| XMPPWebApp | — | 301 passed, 5 skipped |

Debian is WSL. All of it ran against the revisions in the table above. The tests of
Hermod, Styx, TOTP.NET and MetrologicalCBOR.NET were built but not run here.

## Later
### Test suite
- ~~**The far-side tests decide by platform, not by reachability.**~~ The ones
  marked "only inside WSL" ask `OperatingSystem.IsLinux()`, which is a stand-in
  for the real question: can the far side open a connection *to* us? On Windows
  the answer is no because the Hyper-V firewall discards it, and the stand-in
  happens to agree — that is why they run in the container (D103). It would
  also skip on a Windows machine where the firewall rule *has* been set, and it
  would run on a Linux host where something else blocks the way, reporting the
  block as a test failure. The NTS suite measures instead of guessing:
  `TestEnvironment.RequireWslInboundTcp()` probes the path and puts the
  diagnosis into the skip reason. Nothing is wrong today; the reason it is
  right is a coincidence of two firewalls
  ✅ done in D105 — and the coincidence was not the one written here: the
  firewall does not block the path the peer takes, and it does block one this
  entry never suspected
- ~~**`AFailureWhileHandlingAFrame_IsReported` has been flaky under load since
  D68.**~~ Fixed in D69, and the reason was no problem of timing but a race: after the
  building of the connection something is still on its way — the first presence, the
  answer to the fetching of the roster. Did the test switch fall while something of
  that was still arriving at the server, then *that* frame failed first, the server
  ended the stream, and the message with the id sought never went out. The test then
  waited ten seconds for a report that could no longer exist.
  **The race was always there; it became visible only when the OMEMO tests kept the
  machine busy enough** — two of four full runs fell over it. Now the test waits until
  nothing more comes from the client, instead of until `ConnectAsync` returns. **A
  test that falls half the time measures nothing any more** — and the first supposition
  ("too tightly measured") was wrong: no waiting helped, because the report did not
  come late but not at all.
- ~~**`NonzasDoNotAdvanceTheCount` against Prosody fails occasionally** — come out in
  D34, one failure in one full run. The recording is there:

  ```
  Wir haben Nonzas mitgezählt.  Expected: 6  But was: 8
  Prosody hat andere Nonzas mitgezählt als wir.  Expected: 8  But was: 6
  ```

  The client had therefore counted **two** outgoing stanzas more than the three the
  test sends; Prosody acknowledged the expected six. Both assurances fall together,
  because both compare the same number.

  An obvious explanation is already **refuted**: the test sends to itself, so the
  messages come back — but the automatic answers of the client (XEP-0184, XEP-0333)
  demand a `<request/>` or `<markable/>` respectively in the frame, and the test
  messages carry only a `<body>`. They set nothing off.

  Open is thereby **which two stanzas** were counted along. Since D35 the test records
  the outgoing and attaches it to the message — at the next incident what went out
  stands there instead of a number. Twenty targeted executions could not repeat it
  (see D34, D35)~~
  ✅ done in D55 — and the question about the two stanzas was the wrong one: Prosody
  had counted rightly and we did too. The test compared a number where section 2 means
  a relation
- ~~`TheStreamSurvivesABrokenConnection` (D16) has been **no longer reproducible**
  since D33 and the suspicion of back then refuted: forty executions between 519 and
  669 ms at a deadline of 15 seconds. Whether D30 removed it is a fitting explanation
  and no proof. Does it occur again, the message now names the history — then it can be
  cleared up in one attempt (see D33)~~
  ✅ done in D56 — the suspicion was **not** refuted, the measurement could not refute
  it at all: all forty passes got through at the first attempt, and the deadline of 15
  seconds lay only 5.7 seconds above the 9.3 the client may spend on waiting alone

### Server (`libs/Ratatoskr/Ratatoskr/Server/`)
The big lumps stand above under [S1 to S4](#the-server-is-to-become-a-real-server).
What did not appear there and was due all the same is worked through in D49 to D53:
answer the `<resume/>` (had been done since R1, what stayed open was the `h` in the
`<failed/>` — D49), offer SCRAM (had been done since S2, what stayed open was the
unknown account — D50) and stanza errors without a switch (D51 to D53).
**Nothing stands open here at present.**

### Structure
- ~~Move `Jabber.Tests/XMPP/` to `HermodTests/XMPP/`. Deliberately postponed;
  namespaces, the cut of the folders and the double `InternalsVisibleTo` entry in
  `Jabber.csproj` are already laid out for that becoming a copy.~~ ✅ done in D97 —
  only differently than planned: not the test suite wandered to Hermod, but the whole
  protocol into a library of its own (**Ratatoskr**), and the tests with it. The
  preparatory work carried all the same: the cut of the folders and the namespace could
  be taken over unchanged. The double `InternalsVisibleTo` has thereby become one.
- ~~Separate console UI and logger: the standard console logger writes into the same
  console as the input line and takes the prompt apart. An `ILoggerProvider` of its own
  over the synchronised output would be the clean solution.~~ ✅ done in D58 — the
  synchronised output did not exist at all in doing so: the handling of the events
  bracketed every output by hand, without a lock
- ~~Decide about unused public members: use or strike. List in
  [README.md](README.md).~~ ✅ done in D57

---

## Optional

What stands here is not wrong and not urgent: nobody misses it as long as nobody uses
it. A point wanders from here to "Later" as soon as there is a use case at which the
implementation can be checked.

- ~~**XEP-0060 — Publish-Subscribe.**~~ Done in D70 and D71. The reason why the point
  stood here was in the end the way to the implementation: there was no course of
  events at which the correlation could be checked, because the test server said
  `<service-unavailable/>` to every `subscribe`. So the server first (D70), then the
  client (D71) — and the actual find lay in between: a confirmed subscription brought
  nothing in at all, because the protection against spoofing discarded every PEP
  report.

  **What that says about the list:** "no use case" did not mean here that nobody needs
  it, but that no far side could answer it. That is a reason to wait, but a different
  one than the one that stood here

- **TCP transport for the client.** This client speaks XMPP over WebSocket (RFC 7395),
  and the servers it runs against offer it — Prosody, ejabberd and our own test server.
  As long as that stays so, nobody misses the TCP transport.

  The extent has been measured since D34: the client touches the WebSocket directly at
  nine places (connecting, sending, the two receiving paths, breaking off), so it would
  need an abstraction of the transport, to that STARTTLS on the client side and the TCP
  framing. `XmlStreamSplitter` and the STARTTLS negotiation exist on the S2S side
  already, but are shaped for `jabber:server` there. `CreateTcp` — the factory method
  that created a `tcp://` URI and was without function in doing so — was removed in
  D34; a public method that cannot work is worse than none.

  **The way back:** a server this client is to reach that offers no WebSocket endpoint.
  Then the use case is there, and with it the counter-check — Prosody listens on
  127.0.0.1:5222 and would be the touchstone
  (see D34, D48)

- **What the old root README still wanted.** It was a note to self from the beginning
  of the project — a list of XEPs with a dash in front of what was done — and D99 has
  taken its place. What stood on it and is implemented today does not need to be
  repeated here; what stayed open is this, and each one is a group chat away from being
  the same wish:

  | | What is missing |
  |---|---|
  | XEP-0045 | ~~**MUC** — multi-user chat. Without it there is no group, and with it a second roster model, a second presence model and a second delivery path~~ ✅ done in D116, in the visiting half. The warning was right about the presence model and about the delivery path, and the roster turned out to be the one that mattered: not a second model to build but a first one to keep rooms out of. What stood beside it — "no use case" — was wrong the same way D114's was: Prosody and ejabberd both ship a room service, it was simply never switched on |
  | XEP-0313 | ~~**MAM** — message archive on the server. The counter-question to XEP-0013 from D37: an archive that can be searched instead of a store that is handed over~~ ✅ done in D118, in the asking half. The argument for it had moved twice by then: D116 found that a room assigns the name a reply points at *only when it archives*, so archiving was already switched on in both set-ups — the far side was running, unused, before the point was taken up |
  | XEP-0363 | ~~**HTTP File Upload** — the way to send anything that is not text~~ ✅ done in D119, in the asking half. Same story as XEP-0045 and XEP-0313 before it: both services ship the module and it only had to be switched on. What the lane found is not in the protocol at all — it is that two of its questions can only be asked by *going round* our own client, because a client that is written correctly cannot address a slot nobody issued |
  | XEP-0461 | ~~**Replies** — a reference to the message being answered~~ ✅ done in D114. The reason it stood here — "client-to-client, so the servers cannot judge it" — was right about the servers and wrong about the conclusion: the far side did not have to be a server. slixmpp has its own `xep_0461`, and for the part that can actually be got wrong it is a better oracle than a server would be |
  | XEP-0163 | ~~**Avatar over PEP** — the nodes exist since the OMEMO work, the picture does not~~ ✅ done in D122. The nodes were indeed the easy part; what the lane found was that neither far side had personal eventing switched on at all, which is the fourth time in this suite that a module was there all along and had to be asked for |
  | — | ~~**The two clients and files.** Since D119 to D121 the library can send a file, encrypted or not, and neither the console nor the web app can~~ ✅ done in D123, and the avatars that were still missing from the web app in D124. Both clients now do everything D119 to D122 gave the library |
  | — | ~~**A handler for IQs of our own**, for protocol extensions outside the XEP catalogue. Relevant for OCA and e-mobility, and that is the use case that would check it~~ ✅ done in D113. The use case did not arrive first after all — the point was taken up because it was the only one of this list the existing machinery can actually judge: a registered namespace has to reach `disco#info` and the caps hash, and that is behaviour a real server answers about. XEP-0461 beside it stays here for the opposite reason, and the reason is worth keeping: it is client-to-client, so Prosody and ejabberd pass it through without looking, and "we wrote what the specification says" is the kind of check D62 to D65 says is not enough |

---

## Deliberately not implemented

What stands here is decided and does not wait for an opportunity.

- **XEP-0013 — Flexible Offline Message Retrieval.** Carried by the XSF as
  *Deprecated* (version 1.3, 2021-05-04): "Implementation of the protocol described
  herein is not recommended." The offline store stays with the automatic handing in
  later under RFC 6121, section 8.5.2.2.1, and XEP-0160. A successor the document does
  not name; the targeted reading up would lie at XEP-0313 (MAM), which however
  describes an archive and no store (see D37)

---

## Way of working

What has proved itself in this project and should be kept:

- **Secure fixes by mutation.** Green alone proves nothing — turn the fix back and
  check that exactly the responsible tests go red. That is how all corrections so far
  are shown.
- **A thing that works for the wrong reason breaks when the reason is
  corrected, and nothing says so.** D130 taught the library to tell a destroyed
  room from a left one. The web app had been removing the row on `OnRoomLeft`,
  which a destruction used to be - so the correction silently took the row away,
  with nothing red at any point. Whenever a distinction is introduced, go and
  look for everybody who was relying on the two being the same.
- **A round that does not set up the state it means to measure is measuring
  somebody’s default.** Both of the last two findings are this one sentence. D127:
  every room round configured the room before anybody talked, so nothing ever stood
  in the case an ordinary room starts in. D128: no round waited for the far side to
  take notice of a second client, so what it stood in was whichever service was
  forgiving enough not to mind. A **forgiving far side hides a race and a strict one
  shows it** — a message for a bare JID with no available resource is dropped by
  ejabberd and kept by Prosody, and both are allowed. Where two of three counterparts
  are forgiving, the third gets blamed.
- **A sentence saying something is missing is part of the change that adds it.**
  Three READMEs drifted for six to nine commits, and what mattered was never the
  paragraph nobody wrote: it was four "not implemented" lists still naming things
  the same file described as working, one of them copied from another repository
  so that the error travelled. Nothing goes red for this. When a feature lands, go
  and find the sentence that said it was missing - the feature list gets updated by
  whoever is pleased with the feature, and the list of absences by nobody (D137).
- **A measured fact about somebody else's software is worth what the version
  note beside it is worth.** This project writes down how Prosody and ejabberd
  differ, and those notes named the versions twenty times and then stopped
  doing it at D128 - so a session's worth of divergences got recorded against
  "Prosody" and "ejabberd" with no way to tell, later, which ones. Nothing goes
  red for this either: a peer that changes its mind changes it silently, and a
  suite that only ever asks one version will agree with a note that has been
  wrong for a year. Take the version where it is still known - the setup
  scripts print it now - and keep one lane pointed at something newer, so the
  question at least gets asked (D138).
- **Compute against published vectors, not against oneself.** SCRAM and the caps hash
  are checked against RFC 5802/7677 and XEP-0115; two defects came to light through
  that in the first place.
- **Implement the test server independently.** `XMPPServer` counts XEP-0198
  deliberately with logic of its own. Used both sides the same helper function, a
  shared error of thought would stay invisible.
- **A change that crosses a repository boundary moves its pins in the same commit.**
  The code and the revision it was written against are one change; split, they
  produce the one defect that cannot fail on the machine where it was made, because
  the other half is already lying there. The check is narrow: if the diff names an
  API that moved, some pin moves with it, now and not later. Three times in one file
  before this was written down — D99, `a74a127`, D110.
