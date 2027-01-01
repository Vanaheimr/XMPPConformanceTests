# XMPP Conformance & Interoperability Test Suite

[![CI](https://github.com/Vanaheimr/XMPPConformanceTests/actions/workflows/ci.yml/badge.svg)](https://github.com/Vanaheimr/XMPPConformanceTests/actions/workflows/ci.yml)
[![Nightly](https://github.com/Vanaheimr/XMPPConformanceTests/actions/workflows/nightly.yml/badge.svg)](https://github.com/Vanaheimr/XMPPConformanceTests/actions/workflows/nightly.yml)

Two badges, and they answer different questions — which matters more here than
in the sibling suites, because every check in this repository needs a far side
that a hosted runner does not have. **CI** builds the suite against the pinned
submodules on Windows and Debian 13 and runs the two checks that need no peer:
**2 of 2, nothing skipped**. It is a build gate, and the thing it guards is
real — the `InternalsVisibleTo` that gives these tests the server's internals
names this assembly from inside Ratatoskr, so the two repositories can only be
moved together (D99). **Nightly** is where the conformance verdict lives: it
installs Prosody 13, ejabberd 24.12, python-omemo and slixmpp into the container and
runs everything against them — federation, stream management, OMEMO and
XEP-0454 — **153 of 153, nothing skipped**, and then repeats the lane against
Ratatoskr's current master to catch what the pins hide. A third lane, added in
D138 and **informational**, repeats it once more against what Prosody and
ProcessOne publish rather than what Debian ships: everything recorded here about
how the two peers differ is a statement about 13.0.1 and 24.12, and without that
lane nothing would ever go red when a peer changed its mind. When one of the
first two lanes is red, the nightly opens an issue here, or adds to the one that
is still open (D157).

**Both lanes owe zero skips, and that is the point of the split.** Unfiltered
this suite is green at "2 passed, 151 skipped" on a bare runner and green at "153
passed" in the container — the same colour for the run that measured everything
and the run that measured nothing. Selected by category, each lane has a number
it must hit, and any skip at all is a finding (D101).

The larger of the two numbers moves as the suite grows — 29, 33, 35, 38, 39,
40, 45, 52, 59, 65, 71, 89, 93, 99, 103, 107, 113, 117, 121, 127, 131, 133, 137, 139, 141, 142, 144, 150, 153 so far, and `nightly.yml` carries the history beside the figure together with
the revision it was last measured at. The 2 does not, and that is the point of
the split rather than an accident: everything needing a far side is on the other
side of the filter, so the gate growing would be news.

What this repository checks is a claim: that the client and the server of
**[Ratatoskr](libs/Ratatoskr/README.md)** keep to the RFCs and XEPs they
name. Measured twice — against the specifications, and against implementations
nobody here wrote: Prosody 13, ejabberd 24.12, python-omemo, slixmpp, and pyca
`cryptography` as the encryptor for XEP-0454. The setups that produce those far
sides stand under `tools/` and `XMPPConformanceTests/XEPs/Oracle/`, the checks
in `XMPPConformanceTests/`.

**All five are pinned, and each setup says which one it set up before anything
is measured against it** (D138). The two servers come from Debian 13; the three
Python packages and their dependencies from a version table rather than from
whatever PyPI had that minute, because an oracle that changes overnight turns a
red morning into a question about whose change it was. What the newest of each
would do is a question the third nightly lane asks on purpose.

> **Maturity:** experimental — of the thing under test, not of the checks.
> Client and server connect, authenticate and chat against Prosody 13 over
> `wss://`; shown, not claimed, and that distinction is the point of this
> repository: until recently the same stood here about ejabberd, and in fact
> the client could not have logged in to *any* RFC 7395 conformant server,
> because its stanzas went out without a namespace. Connection management and
> error handling are incomplete (see [Known limitations](#known-limitations)).
> Not for production use.

**What stands below is the claim, not the summary of it.** The tables of
conformance state per RFC section and per XEP what holds and what does not, and
each entry is one that a test reaches. Where a limit is a limit, it says so —
an unhonest ✅ costs more than a missing one, because it is the entry nobody
checks a second time.

The protocol itself — client, server, XEPs, federation, OMEMO — has lived since
D97 in **[Ratatoskr](libs/Ratatoskr/README.md)**, a library of its own under
`libs/`, and the console that drives it by hand has lived since E20 in
[XMPPConsole](https://github.com/Vanaheimr/XMPPConsole), a repository of its
own. What stays here is what neither of them can hold: the checks against
foreign implementations, and the setups that produce those far sides. The
decisions behind all of it stand in the [work plan](WORKPLAN.md).

## Authentication

| Method | Status |
|---------|--------|
| SCRAM-SHA-256-PLUS | ✅ Preferred, bound with `tls-server-end-point` — where the far side announces that type (XEP-0440) |
| SCRAM-SHA-1-PLUS | ✅ Above unbound SCRAM-SHA-256, deliberately — the binding matters more than the hash |
| SCRAM-SHA-256 | ✅ Where the far side offers no binding |
| SCRAM-SHA-1 | ✅ Fallback |
| SASL PLAIN | ⚠️ Last fallback |

What is chosen is the strongest mechanism on offer — by the ranking, not by
the order of the announcement. Against the downgrade stand two lower bounds,
both on `XMPPConnection`:

| Property | Effect |
|---|---|
| `PinnedSaslMechanism` | What the last login succeeded with. Works by itself, but only from the second connection on. |
| `MinimumSaslMechanism` | What the caller demands. Works from the first frame on, but has to be set. |

Both are checked *before* the `<auth/>` goes out — with PLAIN the password
would stand in exactly that frame. If the server offers less than one of the
lower bounds demands, no connection comes about and no reconnect is tried.

The pinning is a trust-on-first-use: if the man in the middle is already there
at the very first connection, it pins his downgrade instead of fending it off.
Whoever knows what their server can do therefore also sets
`MinimumSaslMechanism`. What it fends off without any help is the attack that
pays: the client comes back by itself after every break, and a break can be
forced.

## XEP support

Legend: ✅ working · ⚠️ implemented with known gaps · 🚧 present, but off by default · ⛔ deliberately not implemented

| XEP | Name | Status | Note |
|-----|------|--------|-----------|
| XEP-0013 | Flexible Offline Message Retrieval | ⛔ | Listed by the XSF as *deprecated* (version 1.3, 2021-05-04): "Implementation of the protocol described herein is not recommended." The offline store stays with the automatic handing in under RFC 6121 §8.5.2.2.1 and XEP-0160 — see [WORKPLAN.md](WORKPLAN.md), D37 |
| XEP-0030 | Service Discovery | ✅ | disco#info and disco#items, asked and answered. The `node` of the request is mirrored under §3.2; answered are only nodes that name this entity — the caps node with and without the current `#ver` (XEP-0115 §6.2). Every other one, an outdated `ver` included, gets `<item-not-found/>` back together with the request. disco#items answers from `DiscoManager.LocalItems` (empty by default: a client has no sub-units); a `node` is a branch in the tree there and is refused. The test server keeps no nodes and refuses every one |
| XEP-0060 | Publish-Subscribe | ⚠️ | Incoming events are parsed, checked against spoofing and carry their `SubID` from the SHIM header. Outgoing, every request is correlated with its answer: a subscription holds only after the confirmation of the service, `pending` does not count as a confirmation, several subscriptions to the same node stand side by side, and without a `subid` nothing is unsubscribed or configured when there are several. The options per subscription (§6.3) and those of a node (§8.2) are read and set — recorded is only what the service has confirmed, and `<create/>` sends its settings along, so that the node does not stand open in between. Roles are read and granted (§5.7/§8.9); a list with one unreadable entry counts as unreadable entirely. The owner sees the subscribers of their node (§8.8.1) and can remove them (§8.8.2) — remove only: a client that signs others up unasked has no name here. A sign-off from the service (§8.8.4) strikes the subscription from the own books; a grant by event is accepted only when there is an **application of one's own** pending for it (§8.6) — otherwise a service could sign the client up unasked. A `pending` is recorded but does not count as a subscription: "what have I applied for" and "am I subscribed" are two questions. As an owner the client shows incoming applications and answers them (§8.6.1/§8.6.2). Nodes are deleted and emptied (§8.4/§8.5) — **a deleted one takes the subscription to it along, an emptied one does not**, and what is struck is struck per service and not per name: `urn:xmpp:omemo:2:bundles` is called that at every account. Single items are retracted (§7.2); incoming, the retraction is reported with the ids of the items concerned and leaves the subscription standing. See [WORKPLAN.md](WORKPLAN.md), D70–D90 |
| XEP-0085 | Chat State Notifications | ✅ | Sending + receiving |
| XEP-0115 | Entity Capabilities | ✅ | ver string complete under §5.1, together with `xml:lang` and XEP-0128 forms, checked against both vectors from §5.2 and §5.3; answers are verified under §5.4, otherwise there is no cache entry |
| XEP-0128 | Service Discovery Extensions | ✅ | Foreign forms are read, our own delivered over `DiscoManager.LocalForms`; both go into the ver string. Empty by default — see below |
| XEP-0156 | Discovering Alternative XMPP Connection Methods | ✅ | Only the HTTP way, and only as far as it is safe: `host-meta` is loaded over HTTPS alone, and only `wss://` endpoints are taken over. BOSH (`xbosh`) is read and passed over — this client does not speak it. The DNS way over `_xmppconnect` is not missing, it has been removed from the XEP |
| XEP-0160 | Best Practices for Handling Offline Messages | ✅ | On the server side: `normal` and `chat` are stored, `groupchat` refused, `headline` and `error` discarded; a `chat` whose content is nothing but a chat state (XEP-0085) likewise, and without an error to the sender. Handed in at the next non-negative available presence, announced as `msgoffline`. Holds for messages from other servers as well |
| XEP-0184 | Message Delivery Receipts | ✅ | With spoofing protection |
| XEP-0203 | Delayed Delivery | ✅ | The server stamps messages handed in late, the client reads the stamp: `XMPPMessage.Timestamp` is the time at which the message was **written**, `ReceivedAt` that of the receiving, `IsDelayed` the difference. Read only at the outer stanza — a carbon brings the stamp of its inner message along — and only with a zone: a time of day without a zone is none (D59) |
| XEP-0198 | Stream Management | ✅ | Checked against Prosody 13 and ejabberd 24.12, on by default, with resumption; after the resending an acknowledgement is requested, so that the queue empties even without a keepalive; the refusal is evaluated as well — an `h` in the `<failed/>` confirms what the server has processed so far |
| XEP-0199 | XMPP Ping | ✅ | Sending, answering, RTT measurement |
| XEP-0280 | Message Carbons | ✅ | With spoofing protection |
| XEP-0308 | Last Message Correction | ✅ | Receiving: `XMPPMessage.ReplacesId` names the message replaced, `IsCorrection` the fact. Sending: `CorrectLastMessageAsync` corrects the last message **to the same recipient** (section 5), and a correction can be corrected — every one of them naming the original message, as section 5 has said since 1.1.0: what is replaced is the payload, not the identity of the message (Ratatoskr `4b926ff`; before that each correction named the one before it). In the console `/fix <text>`; announced in disco#info (D60). **D135 finished it where it was half done.** In a room it had never been possible at all — a room message was never written down as correctable and the correction would have gone out as a `chat`, which reaches nobody — and that is the case where it matters most, because the wrong word stands in front of everybody until it is replaced. The specification does not say which id a correction in a room names, so the round asks the *other* occupant whether the id they saw is the id it points at; both services reflect the sender’s unchanged. **The web app could read a correction and not send one**, and its room view showed both versions as separate lines with nothing saying which held. It can now do both, by up-arrow in an empty composer — and it refuses where the conversation is encrypted, because a correction can only go out in the clear and carries the very text that was encrypted. The receiving rule of section 5 is enforced where it bites: in a room a correction may only replace a line from the **same occupant**, or anybody present could rewrite anybody else’s words under their name |
| XEP-0424 | Message Retraction | ✅ | **New in D136.** Taking something back, which is not a correction with an empty text: XEP-0308 says *what I wrote was this instead*, this says *forget that I wrote it*, and clients and archives are allowed to treat the two differently. The namespace is `urn:xmpp:message-retract:1` — since version 0.4.0 it no longer hangs on XEP-0422, so what goes on the wire is a plain `<retract/>` beside a XEP-0428 fallback and a XEP-0334 `<store/>` hint, one element for each of the three kinds of reader it has. **In a room the name is the room’s**, which is the one thing this XEP says outright where XEP-0461 arrives at it from the other side and XEP-0308 says nothing — so `RetractableId` is the same expression as `ReplyableId`, one question with one answer. Asked twice against each service, because delivery is not storage: the archive **MUST** keep the retraction, and what becomes of the line it retracts is the service’s choice — **ejabberd drops it from the room archive and Prosody keeps it**, both within the XEP, and with a room archive open to anybody who may enter (D132) the second means a retracted line is still handed to every later reader. In the console `/unsay`; in the web app a *take back* button beside the composer, and the line keeps its place and loses its words. Nothing here pretends it is a deletion |
| XEP-0333 | Chat Markers | ✅ | Sending + receiving, namespace-checked against being confused with XEP-0184 |
| XEP-0384 | OMEMO Encryption | ✅ | Complete, `urn:xmpp:omemo:2` — see the section "End-to-end encryption" further below. Checked against the reference implementation python-omemo in **sixteen** ways, which is more than "it works in both directions": the bundle and the first message each way (D69), then everything past that first message — the second one in a session, a one-time prekey that must not serve twice (D111), messages arriving out of order, both sides opening a session in the same moment, a key transport carrying nothing at all, one message fanned out over four devices with the unreachable one named, and an envelope naming another sender, which our side has to refuse because python-omemo leaves XEP-0420 to the application (D112), and the key exchange that is repeated until an answer comes, in both directions and against the library's own session manager (D152), and a conversation that goes on after both sides opened a session in the same moment (D153), and the empty message somebody sends who only reads: as the answer to a key exchange, and as the heartbeat at a counter of 53 in both directions (D161). **And in a room since D125**, which is where that envelope stops being a formality: the mapping from a nickname to a real address comes from the room service and from nowhere else, so the envelope is the only thing standing between a service and putting words in somebody's mouth. The older `eu.siacs.conversations.axolotl` is spoken in one-to-one chats when it is asked for; it is checked in Ratatoskr and not here (D164) |
| XEP-0420 | Stanza Content Encryption | ✅ | The envelope OMEMO encrypts: `<content/>` with the sender inside it and a padding of random length |
| XEP-0454 | OMEMO Media Sharing | ✅ | **Both halves since D121**, and the lane behind it is the only one here where a file passes through a foreign server that cannot read it. The ciphertext goes to Prosody's and ejabberd's upload services under a random name and `application/octet-stream`; the round fetches it back *without* the key as well, because a round trip on its own passes just as happily when nothing was encrypted at all. And the oracle now answers in the other direction: until D121 every round handed us what pyca wrote and asked whether we read it — which is the easy half, because an implementation can read everything the reference writes and still write something the reference cannot read. **D160 closed the other half of the secret:** the key travels on the address, and sent in the clear the server that stores the file has both. `SendOmemoFileAsync` and `SendOmemoRoomFileAsync` put the address into an encrypted message, and three rounds against each service look at what the server had in hand — every message on both streams, both archives, and the archive of a room as somebody reads it who came in later. The key is in none of them. To somebody without OMEMO nothing is said at all, and never in the clear instead. `SendEncryptedFileAsync` still names the address in the clear |
| XEP-0084 / XEP-0163 | User Avatar over PEP | ✅ | Three rounds against each service, and what they check is **not ours**: that the server pushes a node to a contact whose caps ask for it. Nothing in the test asks for the change — Alice publishes and Bob is told, and the roster subscription, the caps and the decision to deliver are all the server's bookkeeping. It is also the first lane here that needs the two accounts to know each other; rooms, archives and uploads all work between strangers. Its first run found that **neither far side had personal eventing switched on** — `mod_pep` on Prosody, `mod_pubsub` with the `pep` plugin and `mod_caps` on ejabberd — which is the fourth time in this suite that a module was there all along and had to be asked for. **D131 added the fourth round and a third account to ask it with**: one publish, watched at the same moment by a contact and by a stranger. Neither service announces it to the stranger — and **both hand it to her when she asks outright.** XEP-0163 section 5 makes the `presence` access model a service’s mandatory default, and under it (XEP-0060 section 4.5) retrieval wants a subscription of `from` or `both`; she has neither. It could not be told from here whether the node was created open long ago or the model is never consulted, because neither service will answer a configuration query for its own PEP node. Pinned as the measured fact it is, so that a service becoming stricter turns the round red rather than losing the finding |
| XEP-0045 | Multi-User Chat | ⚠️ | The visiting half: entering a room, being in it, following who is in it, leaving — and the one step of the owner protocol without which a room a join created stays locked for everybody else. Checked against the room services of **both** Prosody and ejabberd, thirteen rounds each, over what a single client cannot do at all: a room that did not exist a moment ago, a second person seen from the first, a nickname refused as taken. **Moderating and inviting came in D117**, ten further rounds against each service: a kick names a nickname and a ban a real address — a role lasts for the visit, an affiliation outlives it — and the status codes that tell a departure from a kick now arrive from a service instead of from a fixture this project wrote itself. **D125 added the one piece of the owner protocol that decides whether a room can be encrypted in** (`muc#roomconfig_whois`, section 10.2.1), and the whole form is fetched and sent back rather than patched — a submit carrying only the changed field tells a service every other setting is now unset, and it answers `result` while quietly resetting the password and the member list. **D130 closed the rest of it**: taking a room down (section 10.9), which is not arrangeable from one side at all — a destruction exists only as something a service does to everybody present, and it is not a departure, though it arrives looking exactly like one, with the address of the room everybody was meant to move to as the only difference; and reading back who is on a room’s lists (section 9.5), which is the only way to know an affiliation took, since a `result` says the service accepted the request and nothing about who ended up on any list. **D132 asked what a room’s archive is worth to somebody with no standing in it**, and the answer is not the one to expect: XEP-0313 puts the test at the right to *enter* at the time of the query, so an open room’s archive is readable by anybody who is not an outcast — and both services are right to hand it over. What that makes worth checking is the other half, which no single query can show: the same archive, the same asker, the same query, after a ban. Both shut it. **D133 closed all three of the leftovers**: a password-protected room asked from both sides of the door — the client half had existed since D116 and had never met a room that wanted one; a voice request (section 8.6), which travels as an ordinary message with no body and no status code, so nothing showed it and the person asking waited while every moderator was told and none of them knew it; and holding a nickname (section 7.10), which is XEP-0077 pointed at a room and was therefore being looked for under the wrong namespace all along. Two more places where the services differ: ejabberd names the nickname it holds and Prosody answers `<registered/>` without one — both are section 7.10, so the reading keeps *is there one* and *what is it* apart — and ejabberd’s default room makes a joiner a participant where Prosody’s makes them a visitor. **D134 did the private message** (section 7.5), which needed three occupants and could therefore not have been written before D131: privacy is a statement about who did *not* get something, and with two accounts there is nobody left over to be that person. Asked twice, because delivery is not the only way out — the second round asks whether the service wrote it into the room’s archive, which D132 showed is open to anybody who may enter. Neither service does either wrong. What it found is on this side: a private message is an ordinary `chat` from `room@service/nick`, so the **last-sent table had every occupant of one room under a single key** — and a correction after two private messages carried the id of the one sent to somebody else, to a person who had never seen what it claimed to replace. The table had been right for eighteen entries because nothing had ever been addressed to an occupant. Still not here: asking the service to invent a room name (section 10.1.4). The first run found that Prosody attaches the `<stanza-id/>` a reply in a room must point at only when the room archives — so a room without an archive is one in which nothing can be answered, which is what `ReplyableId` returning null has meant since D114. **D129 asked ejabberd the same question and got the other answer**: it names a message whether the room archives or not, so the sentence above is Prosody’s behaviour and not a rule. Which is why what is checked there is the client’s half — that a reply points at the room’s name or at nothing, never at the sender’s own id — and each service pins it on the side where it is the strict one. **D129 also found who may invite**: every round until then had the *owner* do the inviting, the one person for whom it cannot fail, and ejabberd’s default room refuses everybody else (`muc#roomconfig_allowinvites` at 0) while Prosody’s allows them. The refusal came back as an ordinary message error that nothing could tell apart from any other, while `InviteToRoomAsync` had already answered true |
| XEP-0426 / XEP-0428 / XEP-0461 | Message Replies | ✅ | The reference is two attributes; the part that can be got wrong is the quotation beside it. XEP-0428 points into the body with offsets counted in **Unicode code points** (XEP-0426) and .NET counts in UTF-16 units — the same number for every text a test gets written with, and different at the first emoji. Checked against slixmpp in both directions, which is the only far side able to judge this at all: a reply is client-to-client, so both servers carry it across without looking. With both halves of our counting switched to UTF-16 — internally consistent, and therefore the realistic mistake — Ratatoskr's own 21 reply tests stay green but for one hand-computed constant, and `ReplyOracleTests` goes red in both directions (D114) |
| XEP-0363 / XEP-0066 | HTTP File Upload | ⚠️ | **Both halves since D120, and the only lane here whose interesting part is not XMPP.** The slot is asked for over the stream, the bytes go over HTTPS to an address the service invented, and a second client then fetches them with nothing to identify itself as — none of which one client can arrange with itself. Nine rounds against each service, and **two of them go round our own client on purpose**: a PUT at an address that was never handed out (with and without a borrowed token) and a PUT of a thousand times the length the slot was issued for. Both services answer both with a 4xx. That pair is what decides whether an upload service is a service or a drop box for the whole internet — the download has to be anonymous, because the person a file is sent to is usually on another server and has no account to show; the upload must not be. **D132 added the question the lane had never asked: who is allowed to.** The answer is nobody in particular — XEP-0363 says outright that *anyone who knows the URL SHOULD be able to access it*, so a file is guarded by its address and by nothing else, and that address travels in a message through servers this project does not own. That is the whole argument for XEP-0454, and it now has a round saying it rather than a remark. Beside it, pinned rather than required because XEP-0363 is silent on the point: **neither service lets a slot be filled twice** (ejabberd 403, Prosody 409), which matters because a PUT and a GET URL differing only in the verb would otherwise let anybody who was sent a file replace it under the address the recipient already trusts. **And the test server answers the same four questions since D120**, at `/upload` on the same listener its XMPP WebSocket uses: that is what the transport moved onto Hermod's HTTP server for, and the move found three faults in Hermod that nothing had ever provoked |
| XEP-0352 | Client State Indication | ✅ | Both sides. The server announces `<csi/>` after the login (§4.1) and does not answer `<active/>`/`<inactive/>` (§4.2). Held back is only what will still be true later: presence waits and **the last one per full JID replaces the earlier ones** (§3), a message with text, an `iq`, an error and every nonza go out at once, a chat state (XEP-0085) is dropped — it would not be late on being handed in later, it would be wrong. What was held back goes out **before** the stanza that empties the buffer (RFC 6120 §10.1), and at the end of the connection into the buffer of unacknowledged stanzas. Upper bound `MaxHeldWhileInactive` (default 100); on overflow the buffer goes out instead of anything being thrown away. After a resumption "active" holds again (§5.2) — this is why the client declares itself anew after every setup. In the console `/csi active\|inactive` (D61) |

## RFC conformance

### RFC 6120 — XMPP Core

| Area | Status |
|---------|--------|
| TLS (§5) | ⚠️ `wss://` over the WebSocket transport; `XMPPConnection.ServerCertificateValidator` allows a certificate check of one's own, `null` leaves it to the operating system. No STARTTLS (§5.4) — WebSocket brings TLS along underneath it, but a plaintext `ws://` is not refused |
| SASL negotiation and execution (§6) | ✅ Client and server; the client takes the strongest mechanism on offer and never a weaker one than last time, the server refuses one it did not offer |
| SASL abort (§6.4.4) | ✅ `<abort/>` is answered with `<failure><aborted/></failure>`, the half-begun SCRAM exchange discarded and the stream **not** ended — an abort is a foreseen step, not a violation. On the client connection and on the S2S stream; the initiator of an S2S stream does not answer it, it would be the sender |
| Directory harvesting (§6.5.10, §13.11) | ⚠️ An unknown user name gets the same SCRAM exchange as a known one — made-up credentials from the name and a server key that the account store keeps, claiming the iteration count most accounts have, refused only at the proof. Over PLAIN the server derives for an unknown name as well, so the timing (§13.11) does not tell the two apart either. **What remains:** where accounts differ in their iteration count, one with an unusual count is recognisable as existing — and so is one that has key material for SHA-1 only, by the time PLAIN takes |
| Guessing passwords (§6.4.5) | ✅ Five wrong passwords end the stream (`MaxAuthenticationFailuresPerStream`), and thirty within five minutes shut the address out for the rest of that time, however many connections they were spread over (`MaxAuthenticationFailuresPerAddress`, `AuthenticationFailureWindow`; for IPv6 the /64 counts). From there on every login gets `<temporary-auth-failure/>` before the password is looked at. Never per account: that would be a lock a stranger can turn. **This machine itself is not counted**, because behind a reverse proxy every client looks like it — behind a proxy `AddressOfClient` has to say who is asking, otherwise there is no limit per address, or one that all clients share |
| Resource binding (§7) | ✅ `XMPPConnection.Resource` (default `console-<pid>`, `null` leaves the choice to the server); a `<conflict/>` is followed by a second attempt without a wish, every other refusal breaks off |
| Legacy session (RFC 3921) | ✅ Is skipped when the feature itself carries `<optional/>` |
| Stanza errors (§8.3) | ✅ Type, condition, text and `by` are parsed; pending requests fail instead of seeming to succeed |
| Answer to unhandled IQs (§8.2.3 rule 3) | ✅ Unknown `iq get`/`set` are answered with `<service-unavailable/>` |
| Impossible addresses (§8.3.3.8, §8.1.1.1) | ✅ If the value of the `to` is no JID under RFC 7622, the server answers with `<jid-malformed/>` (error type `modify`) and does not deliver — for `message`, `presence` and `iq` at the same place, before every branch. **Both origins:** from a far side the `from` is checked as well, and before the question of which domain it may speak for — to apply `DomainOf` to something that is no JID compares fragments. An impossible `from` ends the stream under §8.1.1.1 with `<invalid-from/>`, an impossible `to` costs only the stanza (D51, D53). The sender of the refusal is the server itself and not the intended recipient: the address is none, so nobody has looked in there. A stanza **without** a `to` is not affected by this (§8.1.1.1), and an error stanza is not followed by an error (§8.3.1) — it is discarded all the same. What checks is the same RFC 7622 check the client uses for its own addresses |
| Check of the IQ type (§8.2.3 rule 2) | ✅ If the `type` attribute is missing or carries a value other than `get`, `set`, `result` or `error`, a `<bad-request/>` follows with the error type `modify` (§8.3.3.1). Checked in both roles the section names: by the client as a recipient and by the server as an "intermediate router" — there **before** every delivery, so also for what goes to the server address itself, to a local recipient or across the border. Likewise for what comes in from a far side. Without an `id` the refusal goes out all the same and then carries none |
| Stream errors (§4.9) | ✅ Parsed; after a condition that cannot be repeated, the reconnect is left out |
| Branch for incoming frames (§8.1) | ✅ What decides is the **element name**, not a prefix: `<iqbogus/>` is no `iq`, `<presence-probe/>` no `presence`, `<opencast/>` no stream opening. A namespace prefix does not change the type (`<client:iq/>` is an `iq`, `<stream:features/>` and `<features/>` are the same element) |
| Unknown element at stream level (§4.9.3.24) | ✅ On both streams — client as well as S2S — an `<unsupported-stanza-type/>` follows, and the stream ends (§4.9.1.1). Holds for an unknown element in a **known** namespace as well: `<enabled/>` is a proper XEP-0198 element, but it comes from the server and not from the client. For the S2S stream this was measured beforehand instead of assumed: over the full run against Prosody and ejabberd, outgoing as well as incoming, not a single unknown frame arrived there. A frame **without** an element is no unknown element and is passed over — whitespace is allowed as a keepalive (§4.6.1) |

### RFC 6121 — Instant messaging and presence

| Area | Status |
|---------|--------|
| Fetch, add, remove roster, groups | ✅ The groups (§2.1.2.4) were lost halfway until D91: the client sent them, the server read the `<item/>` only as far as its attributes and sent the same entry back in the push without them — and because a push **replaces** the groups of an entry, they vanished at the client with that as well. Now the server keeps them, gives them out in the fetch and in the push, they count for the version of the roster, and they survive a restart |
| Result replaces the cache (§2.1.4) | ✅ A contact removed while the client was logged off is gone afterwards — before, it stayed standing |
| Apply roster pushes | ✅ Adding and not replacing: a push carries only the changed entries |
| Sender validation of roster pushes (§2.1.6) | ✅ Only without a `from` or with our own bare JID; otherwise discarded and reported as spoofing |
| Roster versioning (§2.6) | ✅ Client and server; `<ver/>` is announced, unchanged rosters come as an empty result, pushes carry the new version. The version is a hash over the content — switchable over `XMPPServer.OfferRosterVersioning` |
| Ask for/accept/deny a presence subscription | ✅ |
| Incoming `subscribed`/`unsubscribed`/`unsubscribe` | ✅ Change the subscription state and do not count as presence |
| Message types (§5.2.2) | ✅ `chat`, `groupchat`, `headline`, `normal`, `error`; a missing or unknown value counts as `normal`. To `groupchat` and `headline` nothing is answered by itself — everybody present would see a receipt in a room |
| Delivery rules by type (§8.5) | ✅ To the bare JID: `groupchat` is refused with `<service-unavailable/>`, `error` silently discarded, `headline` to **all** resources with a non-negative priority, `normal`/`chat` to one. To a matching resource: everything, `groupchat` and `error` included (§8.5.3.1). To a resource that does not exist: `chat` as to the account (§8.5.3.2.1), everything else silently discarded. Holds for messages from local clients **and** from other servers — the section speaks of an "inbound stanza" and does not tell the origins apart. A refusal finds the way back across the border |
| Offline store (§8.5.2.2.1) | ✅ Without a reachable resource, `normal` and `chat` are stored and handed in at the next non-negative available presence — with an XEP-0203 stamp, across a restart and announced as `msgoffline` in disco#info. For messages from other servers as well, and that is the ordinary case. Switchable over `XMPPServer.StoreOfflineMessages`; then the sender gets `<service-unavailable/>`, which the same section allows equally. Upper bound `MaxStoredOfflineMessages` (default 100): once it is reached, the new message is refused and no stored one displaced |
| IQ delivery rules (§8.5.1, §8.5.2.1.3, §8.5.2.2.3, §8.5.3.2.3) | ✅ A request to a bare JID is not delivered but answered by the server with `<service-unavailable/>` — exactly once, and for an unknown account likewise, so that the answer betrays no accounts. To a matching resource it is delivered; without a matching resource the server answers. A `result` or `error` is never answered (RFC 6120 §8.2.3 rule 4) and not distributed to a bare JID. Holds for both origins |
| Request to the server address (§8.2.3 rule 3) | ✅ Ping (XEP-0199) and disco#info (XEP-0030) the server answers for itself — to a local client as to a far side, for the information does not hang on who is asking; only the way back differs. What it does not know gets `<service-unavailable/>` instead of silence. **Not** reachable that way are binding, legacy session, carbons and the roster: those change the state of a session or belong to an account — a foreign server asking for the roster gets the same refusal as for every unknown request |
| Message to an unknown account (§8.5.1) | ✅ The section leaves the choice between `<service-unavailable/>` and silence, but it has to be the same one as for an existing account that is not watching right now — otherwise it answers the question "does this account exist?". What is asked is therefore not whether an account exists but whether the store would accept the message: for an unknown one it is empty, and an empty one accepts as long as anything fits in at all. If the store is off or full, both get `<service-unavailable/>`; if it is on, the server keeps quiet for both. For an unknown account nothing is stored (D52) |
| IQ check against presence leaks (§8.5.3.1) | ✅ A request to a resource is delivered only when the recipient shares their presence with the one asking — over the roster (`from` or `both` in **their** half) or over directed presence (§4.6). Otherwise the same answer as for a resource that does not exist; nothing can be read out of the refusal, then. For `result` and `error` it does not hold — the server has to deliver those under the same section |
| Directed presence (§4.6) | ✅ Recorded per resource, emptied on the sign-off, taken back on a directed `unavailable`, and likewise when the recipient sends us a sign-off of their own (§4.6.1, MUST and SHOULD). When the resource becomes unavailable — by a sign-off of its own or by a connection break — the sign-off goes to all recipients of directed presence who do not get it over the roster anyway (§4.6.3 rule 2). A change of status in the middle of the session does not end the promise |
| Presence delivery rules (§8.5.2.1.2, §8.5.3.1) | ✅ Available and unavailable presence goes to the bare JID to all resources, to a full JID to the matching one, otherwise silently nowhere (§8.5.1, §8.5.3.2.2) — for both origins |
| Presence probe (§4.3) | ✅ The server answers it itself and delivers it to no client, whether it comes from a local client or from a far side. A probe to a foreign domain it sends out (§4.3.1). Answered only when the one asking stands in the roster of the one asked with `from` or `both`; otherwise silence, which does not betray an unknown account either (§8.5.1 leaves the choice) |
| Presence priority (§4.7.2.3) | ✅ Read and heeded; a negative priority gets nothing that went to the bare JID, but stays addressable in a directed way. The client sets it over `XMPPConnection.PresencePriority` |

### RFC 7395 — XMPP over WebSocket

| Area | Status |
|---------|--------|
| Subprotocol `xmpp`, `<open/>`/`<close/>` framing | ✅ |
| A server that does not choose `xmpp` (§3.1) | ✅ The client closes the WebSocket with 1002 (Protocol Error) before it has sent anything of XMPP, and says so (D164) |
| Close handshake | ✅ `<close/>` is sent, then up to 3 s waited for the far side, after that the socket is broken off |
| Endpoint discovery (XEP-0156 / `host-meta`) | ✅ Without a given endpoint, `https://<domain>/.well-known/host-meta.json` and after that `.../host-meta` are read; only `wss://` addresses are taken. Without a find it stays at `wss://<domain>:5443/ws` |

The default port is ejabberd-specific and takes effect only when the domain
delivers no `host-meta`. Whoever does not want it gives the URL, e.g. Prosody:
`wss://<host>:5281/xmpp-websocket` — a given endpoint is never overruled.

### RFC 5802 / RFC 7677 — SCRAM

| Area | Status |
|---------|--------|
| Four-step handshake | ✅ |
| Nonce check against MITM | ✅ |
| Server signature verification (constant running time) | ✅ Mandatory — a `<success/>` without a server-final-message breaks the setup off |
| SASLprep (RFC 4013) | ✅ Complete: mapping, NFKC, prohibition tables, unassigned code points and the bidi rules; checked against the example table from §3 |
| Channel binding (`-PLUS`) | ⚠️ One of three types — see below |

### RFC 5929 / RFC 9266 — TLS channel binding

Which of the three binding types SCRAM-…-PLUS can use depends on the TLS
version, and only one of them is reachable from .NET:

| Type | RFC | TLS versions | Status |
|------|-----|--------------|--------|
| `tls-unique` | RFC 5929 §3 | 1.2 and below — undefined under 1.3 | ❌ Not offered |
| `tls-server-end-point` | RFC 5929 §4 | 1.2 and 1.3 — a hash of the server certificate | ✅ Both sides, announced per XEP-0440. Binds the certificate, not the session |
| `tls-exporter` | RFC 9266 | 1.3 | ❌ Blocked on the platform: `SslStream` exposes no TLS exporter |

What that means in practice: Prosody and ejabberd offer `tls-exporter` and take
`tls-server-end-point` from neither side, so against both the client logs in
with unbound SCRAM. Over TLS 1.3 there is no binding this client can perform that either far
side accepts (D108 in the [work plan](WORKPLAN.md)).

Where `tls-exporter` stands in .NET, as of 15 Oct 2026: the API —
`SslStream.ExportKeyingMaterial(label, [context,] destination)`, RFC 5705 /
RFC 8446 §7.5 — passed API review on 29 Sep 2026
([dotnet/runtime#112529](https://github.com/dotnet/runtime/issues/112529),
`api-approved`; the RFC 9266 request itself is
[dotnet/runtime#73118](https://github.com/dotnet/runtime/issues/73118)). Both
carry the milestone *Future*, and **it is not in .NET 11**: neither
`release/11.0` (RC2, GA on 10 Nov 2026) nor `main`, which is already 12.0,
has it in the reference assembly. What .NET 11 does bring is the low-level
`TlsContext`/`TlsSession`, without an exporter; whether the exporter lands on
`SslStream` as approved or on `TlsSession` is still being discussed in the
issue. So .NET 12 at the earliest, and only once an implementation is merged.

`SslStream` is no longer the only way there, though. Since 13 Nov 2026 Hermod
carries a second TLS stack, built on BouncyCastle and chosen per connection,
and its `TLSSession.ExportKeyingMaterial` is what RFC 9266 asks for. The client
does not reach it — it dials through .NET's `ClientWebSocket` — so using it
would mean moving the client to Hermod's own WebSocket client first. Nobody has
tried that yet.

### RFC 7622 — JID handling

`JidUtilities` splits, checks and compares JIDs under RFC 7622; checked against
both example tables from §3.5 (fifteen valid and eight invalid addresses).

| Rule | State |
|---|---|
| Splitting in the order from §3.2 (first `/`, then `@`) | ✅ |
| Localpart: UsernameCaseMapped, plus the exclusions from §3.3.1 | ✅ Mapping rules complete, IdentifierClass from the derived properties under RFC 8264 §8 |
| Resourcepart: OpaqueString, **not** lowercased | ✅ likewise, with the FreeformClass |
| Domainpart: lowercased, NFC | ✅ IDNA2008 label by label (RFC 5891/5892), Punycode computed ourselves (RFC 3492), bidi rule under RFC 5893 over a table generated from `DerivedBidiClass.txt` |
| Maximum length 1023 octets per part | ✅ |
| Comparison: local and domain part case-insensitive, resource part not | ✅ |

The class membership comes from `Precis.DerivedProperty` and thereby from the
ladder in RFC 8264 §8: exception list (RFC 5892 §2.6), Unassigned, ASCII7,
JoinControl, old Hangul Jamo, ignorable characters, Controls, HasCompat,
LetterDigits, OtherLetterDigits, Spaces, Symbols, Punctuation — in that order,
for many code points stand in several of these categories.
`Default_Ignorable_Code_Point`, `Noncharacter_Code_Point` and
`Hangul_Syllable_Type` .NET does not deliver; they stand as range tables in the
source, named with the Unicode version they come from (15.1.0).

The domain part goes through `Idna` — the same building blocks, but the ladder
from RFC 5892 §1 instead of the one from RFC 8264 §8, and therefore different
answers: an underscore belongs in a local part and in no label, a symbol in a
resource part and in no label. An A-label (`xn--…`) is decoded, checked against
the label rules and computed back; if the back-computation yields a different
spelling, it is refused. Address literals (`127.0.0.1`, `[::1]`) are exempt
under RFC 7622 §3.2.

If a single label carries right-to-left characters, the whole name is a
*bidi domain name* (RFC 5893 §2), and then **all** labels have to meet the six
conditions — the ones of pure ASCII as well. `9abc.example` is therefore a
valid domain name and `9abc.אבג` is not. The bidi classes stand in
`libs/Ratatoskr/Ratatoskr/Common/BidiClasses.cs`, generated by
`libs/Ratatoskr/tools/unicode/generate-bidiclass.py`
from `DerivedBidiClass.txt`.

The context-dependent rules from RFC 5892 appendix A are implemented in full —
for local parts as for domain labels. They do not hang on the code point but on
its surroundings: `col·la` is a Catalan word and a valid local part,
`co·lla` is not. The properties needed for that
(`Canonical_Combining_Class`, `Joining_Type`, `Script`) stand in
`libs/Ratatoskr/Ratatoskr/Common/ContextTables.cs`, generated by
`libs/Ratatoskr/tools/unicode/generate-contexttables.py`.

**One deliberate deviation:** example 18 of table 2
(`juliet@example.com/ foo`, a leading space in the resource part) is accepted.
The table lists it as a non-JID, but the rule for it is missing — the
OpaqueString profile expressly allows spaces. For a router, accepting is
besides the more cautious choice: to refuse an address other servers hold to be
valid loses messages.

## Spoofing protection

With three kinds of message the client checks the sender before it processes
them:

1. **Carbons (XEP-0280)** — have to come from our own bare JID (that is, from
   our own server). Otherwise any contact could smuggle in arbitrary messages
   as supposedly sent by ourselves.
2. **Receipts (XEP-0184)** — have to come from the bare JID of the original
   recipient.
3. **PubSub events (XEP-0060)** — have to come from the configured PubSub
   service **or from the one this node was subscribed at**. The second
   permission hangs on the node and not on the sender: whoever subscribed to
   the one node at Bob has not allowed Bob to send events about every other one
   he can think of. Without it no PEP event got through at all — under XEP-0163
   it comes from the account itself and therefore counted as a forgery every
   time.
4. **Roster pushes (RFC 6121 §2.1.6)** — have to come without a `from` or from
   our own bare JID. Otherwise any sender could smuggle contacts into the local
   roster or delete them from it.

5. **Caps answers (XEP-0115 §5.4)** — a disco#info answer goes into the cache
   under `node#ver` only when its SHA-1 hash yields exactly that `ver` value.
   Otherwise anybody whose presence arrives here could announce the `node#ver`
   pair of a widespread client, answer with a list of their choosing and thereby
   foist it on every further contact that announces the same pair.

## Project structure

**Four repositories, and the cut between them is what each one needs to
exist.** Ratatoskr needs nothing but a checkout — it tests itself. The console
and the web application need Ratatoskr. What is here needs Prosody, ejabberd and
python-omemo, and that is why the setups producing them stand here as well and
nowhere else.

The two applications are checked out under `libs/` and built against the
Ratatoskr pinned *here*, not the one they pin themselves — which is deliberately
a different revision as often as not, and is what has caught four signature
changes before the other repository reached them (D99, D110). Both carry their
own libraries as submodules so that a plain clone of either builds; nothing here
may therefore init recursively, or two revisions of the library under test would
end up in one solution.

**Building this solution needs npm**, which it did not before D112's round:
XMPPWebApp embeds a webpack frontend and its build runs `npm ci` and
`npm run build` unless `-p:SkipFrontendBuild=true` is given. Neither workflow is
affected — `ci.yml` and `nightly.yml` both build
`XMPPConformanceTests/XMPPConformanceTests.csproj` by name and never the
solution file.

The namespace is flat throughout: `org.GraphDefined.Vanaheimr.Ratatoskr` (like
`Hermod.DNS` and `Hermod.HTTP`); the folders only group. One file per type:

```
XMPPConformanceTests/                    the checks against foreign peers
├── Federation/                          S2S against Prosody 13, ejabberd 24.12
├── StreamManagement/                    XEP-0198 against the same two
├── XEPs/                                OMEMO and XEP-0454 against references
│   └── Oracle/                          python-omemo, slixmpp and a pyca encryptor,
│                                        copied next to the assembly at build
└── Infrastructure/                      TestCategories (which lane a check is
                                         in), TestEnvironment (can the far side
                                         dial in), ForeignSide (the one door to
                                         WSL or the container), and the guard
                                         against internal errors

tools/                                   the foreign far sides
├── prosody/setup.sh                     Prosody 13, no root needed
└── ejabberd/setup.sh                    ejabberd 24.12, no root needed

Directory.Build.props                    one build tree per platform:
build/windows, build/linux               Windows and WSL share this checkout
                                         over /mnt/d and used to share bin/,
                                         where a test host built for the other
                                         platform made `dotnet test` print
                                         nothing at all

libs/Ratatoskr/Ratatoskr/                the protocol
├── Client/       XMPPClient, XMPPMessage, MessageType
├── Common/       JIDs (RFC 7622), PRECIS, IDNA, Punycode, bidi classes,
│                 stanza names and namespaces, XML escaping
├── Auth/         SCRAM (RFC 5802/7677), SASLprep, mechanism policy
├── Connection/   XMPPConnection: WebSocket I/O, negotiation, stanza routing
├── Errors/       stanza and stream errors
├── Rosters/      roster, subscription states, stanza building
├── Server/       XMPPServer, XMPPSession, S2S, accounts, PEP
└── XEPs/         one folder per XEP, named after its number

libs/Ratatoskr/tools/                    generated tables
├── unicode/      bidi classes and the context tables from RFC 5892 appendix A
└── stringprep/   the StringPrep tables from RFC 3454

libs/XMPPConsole/                        the console that drives the protocol
└── XMPPConsole/, XMPPConsole.Tests/

libs/XMPPWebApp/                         an HTTP server in front of the client
└── src/XMPPWebApp/, src/XMPPWebApp.Tests/, src/Frontend/
                                         the last one is TypeScript and webpack,
                                         embedded into the assembly as manifest
                                         resources at build time
```

The XEP managers get their sending function injected as a `Func<string, Task>`
and do not know the transport — they are thereby testable independently of
`XMPPConnection`. The complete tree stands in the
[README of Ratatoskr](libs/Ratatoskr/README.md#project-structure).
## Tests

```bash
# Everything against a foreign implementation - needs the setups from tools/
dotnet test XMPPConformanceTests/XMPPConformanceTests.csproj

# The protocol against itself - the large part, needs nothing but a checkout
dotnet test libs/Ratatoskr/RatatoskrTests/RatatoskrTests.csproj
```

**Two variables decide whether the first command measures anything.** The
far-side checks look for the test CA the setups generate, and without them every
one of them skips with "points at no test CA" — a green run that measured
nothing, which is the failure this repository has been caught by twice (D54,
D97):

```bash
export JABBER_PROSODY_CERTS="$HOME/prosody-test/certs"     # inside WSL or Linux
export JABBER_EJABBERD_CERTS="$HOME/ejabberd-test/certs"
```

From a Windows host the same two point at `\\wsl.localhost\Debian\home\<you>\…`
instead; both `setup.sh` print the line for the side they were run from. They
still say `JABBER_`, which is what this suite was called until E20 — renaming
them would silently skip every check on every machine that had not been changed
over, and a rename that needs the skip count to be noticed is one to make
deliberately (D99).

The suite is driven in two lanes, and **each owes zero skips**:

```bash
# The gate: everything that needs no far side. 2 of 2, on Windows and on Linux
dotnet test XMPPConformanceTests/XMPPConformanceTests.csproj --filter "TestCategory!=WSL"

# The verdict: with Prosody, ejabberd and the oracles up. 153 of 153
dotnet test XMPPConformanceTests/XMPPConformanceTests.csproj
```

The `WSL` category is named after the developer's machine and means "needs a
far side": on Windows that is WSL, in CI the `debian:13` container, where the
peers are native on the same loopback and the checks that need the peer to dial
*in* run instead of skipping.

NUnit in the same versions as `RatatoskrTests` (NUnit 5.0.0, NUnit3TestAdapter
6.3.1, Test.Sdk 18.12.0). The fixtures are grouped by topic; the namespace stays
flat throughout at `org.GraphDefined.Vanaheimr.Ratatoskr.Tests`, the folders
only group:

```
libs/Ratatoskr/RatatoskrTests/
├── Infrastructure/     base class of all fixtures, guard against internal errors
├── Common/             JIDs, stanza names, namespaces, IQ types, XML splitter
├── Auth/               SASL/SCRAM, mechanism policy, accounts and certificates
├── Streams/            negotiation, binding, TLS, deadlines, reconnection
├── StreamManagement/   XEP-0198: counting, acknowledging, resuming
├── Federation/         S2S: dialback, SRV, TCP/WebSocket, between two of ours
├── Routing/            delivery rules, several resources, offline store
├── Rosters/            roster, subscriptions, versioning, push safety
├── Stanzas/            building, parsing and errors of single stanzas
└── XEPs/               XEP-0115 caps and the payloads of the other XEPs

XMPPConformanceTests/
├── Infrastructure/     the guard against internal errors, the test categories,
│                       the inbound probe and the one door to the far sides
├── Federation/         S2S against Prosody 13 and ejabberd 24.12
├── StreamManagement/   XEP-0198 against the same two
└── XEPs/               OMEMO against python-omemo, XEP-0454 against pyca,
    │                    XEP-0461 against slixmpp
    └── Oracle/         the reference scripts, copied to the output at build
```

**Here stands what needs a far side nobody here wrote, and nothing else.**
Since E19 that is the whole content of this suite; since E20 the console tests
have followed the console into its own repository. The division is by what a
run needs: Ratatoskr tests the library against itself and gets by with a
checkout, so a hosted runner can execute all of it. What is here needs Prosody,
ejabberd, python-omemo and slixmpp — and therefore lives where the setups that produce
them live, in `tools/`.

**The number of skipped tests is the health check of the run**, and it is read
per suite. In `XMPPConformanceTests` it stands at **6** when Prosody, ejabberd
and the OMEMO oracle were ready; every higher number means that something was
not checked at all. Those six are no omission but a limit of the environment:
they need the **incoming** way, which the Hyper-V firewall discards from WSL to
the Windows host (see below). In `RatatoskrTests` it stands at **1** — the test
for a property that exists only in STARTTLS operation.

### XMPPServer

`libs/Ratatoskr/Ratatoskr/Server/` holds a real XMPP server: over WebSocket
(RFC 7395) to clients, over TCP (RFC 6120) to other servers. Until D97 it lay
in the main project so that it would travel along on the move into a library —
that move has happened, and its namespace is now `…Ratatoskr.Server`. It goes
far enough for several real `XMPPClient` instances to log in at the same time
and talk to each other:

- TLS: `wss://` with a self-signed certificate the constructor creates
  (RFC 6120 §5). `new XMPPServer(useTLS: false)` switches back to `ws://`,
  which is meant for troubleshooting with a capture
- SASL: SCRAM-SHA-256, SCRAM-SHA-1 and PLAIN, offered in that order. Which
  mechanisms they are to be is steered by `OfferedSaslMechanisms`; one that was
  not offered is refused even when a client tries it
- Credentials under RFC 5802 §3 — salt, iteration count, `StoredKey` and
  `ServerKey` per mechanism. No plaintext password, not even for PLAIN: that
  one checks by deriving anew from the password offered
- An **unknown user name** gets the same exchange as a known one: made-up
  credentials from the name and a server key — different ones per name, always
  the same ones for the same name — and the refusal comes only at the proof.
  Otherwise the answer to "does this account exist?" would stand in the course
  of events, no matter which error word came with it (RFC 6120 §6.5.10). Over
  PLAIN, where the course of events is the same anyway, it is derived for both
  alike, so the answer does not stand in the running time either (D159)
- **Guessing is limited** per stream and per remote address, never per
  account. Behind a reverse proxy `AddressOfClient` has to be set (D159)
- Accounts and rosters over `IXMPPAccountStore`: `InMemoryAccountStore`
  (default) or `FileAccountStore` for a stock that survives the restart
- Routing by domain: what does not belong here goes out over `IServerLinks`; an
  unreachable domain is answered with `<remote-server-not-found/>`.
  `DirectServerLinks.Connect(a, b)` connects two instances in the same process,
  without any network — for tests, not for operation.
  `WebSocketServerLinks.Connect(a, b)` does the same over a real WebSocket S2S
  stream (`S2SStream`, its own handshake under RFC 7395 §3.4, subprotocol
  `xmpp-server`): a forged sender ends there not only the delivery but the
  stream and the connection (RFC 6120 §8.1.1.1, §4.9)
- Two S2S transports under the same protocol layer (`S2SStream`):
  `WebSocketServerLinks` (RFC 7395 framing, subprotocol `xmpp-server`, only
  between instances of this server) and `TcpServerLinks`
  (`jabber:server` streams over TCP under RFC 6120 — the way to ejabberd and
  Prosody). What differs is only the framing (`IS2SFraming`) and that TCP has
  to break the stream into elements over `XmlStreamSplitter` first
- XEP-0288 Bidirectional Server-to-Server Streams: both directions over one
  connection. Without the extension each side answers over an *own* outgoing
  connection (RFC 6120 §4.1) — behind NAT, behind a firewall or without a DNS
  entry the answer is then lost, and silently at that. Two switches, because
  they are two things: `OfferBidirectionalStreams` announces them on incoming
  connections, `RequestBidirectionalStreams` asks for them on outgoing ones.
  Over the way back nothing goes before the far side has identified itself and
  nothing for a foreign domain. On both S2S transports, checked against Prosody
  13 and ejabberd 24.12 in both directions.

  Announced are **both** namespaces (`urn:xmpp:features:bidi` and
  `urn:xmpp:bidi`), and both are read as well. The XEP knows only the first for
  the announcement; ejabberd 24.12 puts the enabling element into the features
  and picks up only the second. Observed, not assumed — with the XEP form alone
  it does not take our way back. Unambiguous it stays all the same: the
  enabling element is called `urn:xmpp:bidi` in both readings
- Kept subscription requests (RFC 6121 §3.1.3): whoever is not connected gets
  their requests at the next login — and again at every further resource, until
  they agree or refuse. What is kept is the complete stanza together with its
  `<status/>`, exactly one per sender, and with an upper bound per account. No
  roster entry comes about in doing so: the security warning of that section
  forbids it before the agreement
- Subscription pre-approval (RFC 6121 §3.4): a contact can be allowed before
  they ask; their later request the server answers itself and does not deliver
  it to the user at all. Announced as `urn:xmpp:features:pre-approval`, on the
  client side `PreApproveContactAsync`
- Subscription handshake across the domain border (RFC 6121 §3): each side
  keeps its own half of the roster, and an applicant who may see the contact
  anyway is answered directly by the server of the contact (§3.1.4)
- SRV resolution (RFC 6120 §3.2.1): far sides are found over
  `_xmpp-server._tcp.<domain>` instead of being entered by hand, with the order
  from RFC 2782. An entry by hand takes precedence; the certificate is checked
  against the domain that was sought, never against the host name from the SRV
  entry
- SASL EXTERNAL on the TCP route (XEP-0178): the domain of the far side is
  shown over its TLS certificate instead of over a dialback query.
  `CertificateIdentity` reads the dNSName entries — with a SAN present the
  common name no longer counts (RFC 6125 §6.4.4), wildcards do not hold
- STARTTLS on the TCP route (RFC 6120 §5.4), the default of `TcpTlsMode`. It is
  announced as `<required/>` and is required: whoever declines the encryption
  or does not offer it at all gets no stream — and no unencrypted one
- Dialback (XEP-0220) on both S2S ways: the domain of the far side is shown,
  not believed. For that the accepting server asks **not** the one who wants to
  identify itself but the address on record for that domain — over a
  short-lived connection of its own. Before a passed dialback the stream
  carries no stanza
- Resource binding with a unique resource per connection
- Routing of `message`, `presence` and `iq` between the sessions
- Presence only to those entitled (RFC 6121 §4): contacts with `from` or `both`
  plus our own further resources. Along with presence probes, the handing in of
  the contact state on login and the sign-off at the end of the connection —
  even when it breaks and the client itself can say nothing more (§4.5.2)
- Subscription handshake (RFC 6121 §3): `subscribe`/`subscribed`/`unsubscribe`/
  `unsubscribed` change the rosters of **both** sides and set off roster pushes;
  `ask='subscribe'` holds a pending request fast
- XEP-0280 carbons (`sent` and `received`) between resources of one account
- server-side roster with roster push
- XEP-0163 Personal Eventing as a subset: an account can publish into PEP
  nodes, anybody can fetch them, and contacts with `from` or `both` are
  notified. **The server answers for the account and not the client** —
  otherwise an OMEMO bundle would be fetchable only while its owner is online.
  What is missing: filtered notifications over XEP-0115. Node configuration
  and access models have been here since D97 — a node set to `authorize`
  leaves a subscription pending rather than granting it
- XEP-0060 §6.1/§6.2 subscriptions to PEP nodes: `<subscribe/>` and
  `<unsubscribe/>` with a `subid`, together with the refusals of the XEP —
  `<item-not-found/>`, `<invalid-jid/>`, `<not-subscribed/>`,
  `<invalid-subid/>`, `<subid-required/>`. **A subscriber gets the
  notifications even without a presence permission.** Only the one it belongs
  to may set the `jid` — otherwise anybody could sign anybody up or, worse,
  sign them off
- Several subscriptions of the same JID to the same node: every `subscribe`
  creates one, delivery is **per subscription** with the SHIM header `SubID`
  (§12.20), and unsubscribing without a `subid` is refused when there are
  several. An express subscription displaces the presence delivery, so that the
  number of deliveries does not depend on who happens to stand in the roster
- XEP-0060 §8.1/§8.2 creating and configuring nodes: `<create/>` with an
  optional form, `<configure/>` in the `#owner` namespace, and **only the
  owner**. A created node exists before anything stands in it. Fields that take
  effect: `pubsub#max_items` (a smaller limit holds at once),
  `pubsub#persist_items` (a node without storage only notifies),
  `pubsub#access_model` and `pubsub#roster_groups_allowed`. Offered are **all
  five** models — `open`, `presence`, `whitelist`, `roster` and `authorize`;
  what is no model name is refused instead of being shortened to `open`
- The access model is enforced: `presence` locks out, on fetching and on
  subscribing, whoever may not see the presence of the owner
  (`<not-authorized/>` with `<presence-subscription-required/>`); the owner
  always gets to their node. **It betrays that the node exists in doing so** —
  that is how XEP-0060 §6.5.3 provides for it, and for a node whose bare
  existence would be a secret, `presence` is the wrong means
- XEP-0060 §7.1.5 `<publish-options/>`: the conditions of a publication are
  checked — the node comes about to fit or the publication is refused with
  `<conflict/>` and `<precondition-not-met/>`. With that the condition OMEMO
  has always sent along has an effect (XEP-0384 §5.2: a bundle has to be openly
  fetchable)
- XEP-0060 §4.1/§8.9 roles per node: a `publisher` may write into a foreign
  node (the event comes from the owner all the same), an `outcast` gets to no
  node and **loses existing subscriptions**, a `member` gets to a node with the
  access model `whitelist`. The owner is the account and cannot be moved;
  `publish-only` is refused instead of offered. The roles are managed by the
  owner (§8.9), our own are listed by §5.7
- A third access model, `whitelist`: in comes whoever the owner has expressly
  put on it — `member` or `publisher`. **The difference from `presence`:** a
  presence permission comes about in passing, a list does not. The lockout
  stands above both models
- XEP-0060 §5.6 `<subscriptions/>`: all subscriptions of the one asking across
  all nodes, with id and state, restricted to one node on request. **Only our
  own** — whoever were allowed to enumerate foreign ones would learn who is
  interested in what. No subscriptions are an empty list and no error
- XEP-0060 §8.8 the subscribers of a node — **the other direction from §5.6 and
  deliberately so:** there foreign subscriptions are kept quiet about, because
  they would be information about human beings; here the question is not "where
  does this human being hang everywhere" but "who hangs on my node", and that
  one the server answers for the owner. Every entry names its id, so the same
  JID several times — without it none of their subscriptions could be told from
  the other. Removing goes with `subscription='none'`: with a `subid` exactly
  one, without a `subid` all of that JID, for the owner means the human being
  and not the books. What nobody finds is not removed but refused. **Sign
  somebody up the owner cannot** — that is exactly what §6.1.3.1 prevents on
  the other side, and one's own node changes nothing for the one whose inbox
  fills up. A `subscribed` for an existing subscription is valid all the same:
  a list that cannot be sent back unchanged would be no state
- XEP-0060 §8.8.4 **whoever was ended without being asked learns of it** — an
  event with node, JID and id, and **one per ended subscription**: if only one
  came on a `none` without a `subid`, the receiver would know of one id that it
  has ended and nothing of the other. Likewise on the lockout (§8.9.4) — there
  without naming the role: what they are at that node is none of their
  business, that they no longer get it, is. What is reported is what happened,
  not what was instructed; a refused instruction signs nothing off. A
  `headline` and thereby **nothing for the store** (XEP-0160): whoever was
  offline does not learn of it — and finds it at the next connection over §5.6,
  where the state of now stands and not the one of back then
- XEP-0060 §4.5/§8.6 `authorize`: **the only model where subscribing and
  getting in are two things.** Anybody may ask — the asking is the procedure —
  and the answer is a `pending`: the accepted question and not the grant. Until
  the approval nothing arrives, neither over a subscription nor over the
  presence, and nothing can be fetched either. The owner is presented with the
  application as a form (§8.6.1, `pubsub#allow` stands on "no" — a form that
  already stands on yes turns clicking it away into a grant) and answers it
  either with that (§8.6.2) or over the subscriber list (§8.8.2). **Two doors,
  one room:** the list is the view of an administrator, the form that of a
  human being. A "no" to a question from before ends no subscription granted in
  the meantime
- XEP-0060 §7.2 `<retract/>`: a single item is taken back — by the one who
  would also be allowed to publish. **Whoever may write may also retract**; to
  keep a publisher away from foreign items would mean remembering who wrote
  which, and without that store every finer rule would merely be claimed. An
  item that does not exist is refused with `<item-not-found/>`, a node without
  storage with `<unsupported feature='persistent-items'/>` as with the
  emptying. **The event goes the same way as a publication** — per
  subscription, with a `subid`, and a silenced one stays quiet: a retraction is
  a delivery and no message about the node. The last item retracted leaves the
  node standing
- XEP-0060 §8.4/§8.5 deleting and emptying nodes, both only for the owner.
  **What is deleted is the node, what is emptied only its content** — after the
  emptying it goes on publishing to the same receivers, after the deleting to
  nobody. A deleted node takes items, settings, subscriptions **and roles**
  along: if the roles stayed standing, the next node of the same name would
  inherit a lockout list nobody sees any more. A node without storage cannot be
  emptied (§8.5.3.2, `<unsupported feature='persistent-items'/>`) — a `result`
  would be the information that something had been emptied. Both are reported
  (§8.4.2/§8.5.2), and **once per subscriber and without a `subid`**: what ends
  is not a subscription but the node; to name an id would mean the others go on
  existing. A second event under §8.8.4 therefore does not follow
- XEP-0060 §6.3 configuration per subscription as a data form (XEP-0004) with
  **exactly one field**: `pubsub#deliver` silences this one subscription
  without ending it — and a silenced one does not fall back on the presence
  delivery either. A field that did not stand in the offer is refused instead
  of passed over; a `set` without a form likewise. What the server cannot do it
  does not offer: a `pubsub#digest` that has no effect would be a promise
  without cover, and absent digests look like quiet
- XEP-0352 Client State Indication: if a client declares itself inactive, the
  server holds back what can wait — presence (only the last one per full JID),
  delivery receipts, markers. A chat state is dropped instead of kept, for an
  "is typing" from before is no longer a late piece of information on being
  handed in later but a wrong one. Messages with text, `iq`, errors and nonzas
  go out at once unchanged
- XEP-0198 Stream Management with an **own, independently implemented**
  counting — the server deliberately does not use the same helper as the
  client, otherwise the tests would check both sides with the same logic
- Stanza and stream errors on demand: `StanzaErrorIq(…)` and
  `session.SendStreamErrorAsync(condition)` — the latter ends the stream as
  well, as RFC 6120 §4.9.1.1 demands it: send the error, `<close/>` under
  RFC 7395 §3.6, lay the connection down
- Offline store under RFC 6121 §8.5.2.2.1 and XEP-0160, with an XEP-0203 stamp;
  `StoreOfflineMessages` switches to the equally allowed counter-way
  (`<service-unavailable/>` to the sender). A `chat` whose content is nothing
  but a chat state is discarded — the only message this server drops in
  silence, and that because a chat state promises nothing
- `OnInternalError` reports when the processing of a frame ends with an
  exception — together with the frame. After that the stream ends with
  `<internal-server-error/>` (RFC 6120 §4.9.3.8 and §4.9.1.1), followed by
  `<close/>` under RFC 7395 §3.6: what the frame was to change is half changed,
  and a stream about whose state the two sides have different ideas is none any
  more. The test collection hangs a guard on the event that treats every report
  as a programming error; `FailFrameHandling` reaches the path deliberately.
  It no longer hangs **on** a fixture registering it: every server reports its
  creation over `OnInstanceCreated` (internal), and the guard finds it from
  there — in a fixture that will exist tomorrow as well (D54)
- Switches for error cases: `CompleteCloseHandshake`, `RouteStanzas`,
  `BroadcastPresence`, `DeliverCarbons`, `AnswerPings`,
  `OfferStreamManagement`, `AnswerAckRequests`, `SwallowClientStanzas`
  (discards incoming stanzas before they are counted — the only way to a stanza
  that leaves the wire and still does not arrive),
  `SweepResumableStreams` (halts the sweeper — the only way to a stream whose
  deadline has run out while it is still standing there),
  `FailPings`, `FailDiscoInfo`,
  `FailBind`, `SessionRequired`, `ConflictOnUsedResource`,
  `CorruptScramSignature`, `OmitScramSignature` — the last two for the
  cross-check to the second half of SCRAM: a server that does not know the
  password cannot produce the server signature, and the client has to refuse
  the login then
- `DeliverAfterBind`: frames the server sends immediately after the bind answer
  — that is, right into the setup phase of the client. A `{jid}` in them is
  replaced by the bound full JID.

```csharp
var alice = await ConnectClientAsync("alice");
var bob   = await ConnectClientAsync("bob");

bob.OnMessage += (timestamp, sender, m, ct) =>
{
    Console.WriteLine($"{m.FromBareJid}: {m.Body}");
    return Task.CompletedTask;
};

await alice.SendMessageAsync(bob.BareJid, "Hello Bob!");
```

Connection breaks are simulated by `Server.KillAllSessions()`, single resources
by `Server.SessionOf(fullJid)!.Kill()`.

Because the certificate is self-signed, no machine trusts it. The client
therefore needs a check of its own; `Server.IsOwnCertificate` pins the
fingerprint of exactly this server:

```csharp
var connection = new XMPPConnection(jid, password, Server.Uri)
{
    ServerCertificateValidator = Server.IsOwnCertificate
};
```

A check that returns `true` across the board would be shorter — but it would
take the authentication away from TLS and would let the tests pass against a
foreign far side as well.
#### What the server lacks for production use

The name no longer says so — until recently the class was called
`FakeXMPPServer`. It is meant as a far side for tests and development, not as a
server implementation:

- **TLS without STARTTLS and without compulsion.** The server speaks `wss://`
  with a self-signed certificate created at runtime (RFC 6120 §5). What is
  missing: STARTTLS (§5.4), a way to deposit a certificate of one's own, and
  the possibility of forbidding `ws://` — `new XMPPServer(useTLS: false)` still
  delivers plaintext.
- **SCRAM with channel binding, over one binding type.** Offered are
  SCRAM-SHA-256, SCRAM-SHA-1 and PLAIN, and over TLS the `-PLUS` variants of
  the two SCRAMs, bound with `tls-server-end-point`. `tls-exporter` (RFC 9266),
  the binding TLS 1.3 is meant to use and the one Prosody and ejabberd offer, is
  out of reach because .NET exposes no TLS exporter; `tls-unique` does not exist
  under TLS 1.3. Against those two far sides the client therefore logs in with
  unbound SCRAM — it binds only where the server names `tls-server-end-point`
  in its XEP-0440 announcement (D108 in the [work plan](WORKPLAN.md)).
- **The downgrade protection is a trust-on-first-use.** `PinnedSaslMechanism`
  covers every connection from the second on; the very first is covered only
  for whoever sets `MinimumSaslMechanism` themselves. And the pinning lives in
  the object: a new process starts without it again.
- **No creating of accounts over XMPP** (XEP-0077) and no password change —
  accounts come about only over `AddAccount`.
- **The account store is unencrypted.** `FileAccountStore` creates a JSON file
  without set access rights. Passwords do not stand in it, but the keys stored
  allow a login to be checked.
- **Kept requests have an upper bound** (RFC 6121 §3.1.3,
  `MaxStoredSubscriptionRequests`, default 100). Once it is reached, the new
  request is discarded — the applicant learns nothing of it, and the contact
  never sees it. That is the answer the section itself recommends to the danger
  of exhaustion, but it stays a silent loss.
- **The offline store lies in the account store and unencrypted.**
  `FileAccountStore` writes the complete stanzas into the same JSON file as the
  credentials — message texts in the clear, without set access rights. A real
  server keeps the two apart and would besides have an expiry time for the
  store; here a message stays lying until somebody fetches it. What is missing
  as well: to look at the store and fetch from it one by one, instead of having
  it break over you on login — XEP-0013 could do that and is deliberately not
  implemented (see above).
- **A probe to an unknown account stays unanswered.** RFC 6121 §8.5.1 leaves
  the choice between `<unsubscribed/>` and silence; this server keeps quiet, so
  that an unknown account looks exactly like an existing one without a
  permission.
- **A far side reaches only the information about the server, not the state of
  a session.** Ping and disco#info to the server address are answered across
  the server border as well (since D36); binding, legacy session, carbons and
  the roster on the other hand belong to a session or an account and stay
  unreachable for S2S — a foreign server asking for them gets
  `<service-unavailable/>`.
- **Two foreign far sides, no more.** Against Prosody 13 and ejabberd 24.12
  both S2S directions and both means of identification are checked (STARTTLS,
  SASL EXTERNAL, dialback under XEP-0220 in both roles, XEP-0288). Both setups
  stand in `tools/`, the tests for them in
  `libs/Ratatoskr/RatatoskrTests/Federation/`; without the servers they skip
  themselves. What the
  second server brought to light did not stand in the first run: ejabberd
  announces bidi in the namespace of the enabling element, and we overlooked
  the offer because of it. A third server would probably find a third thing.
- **Federation.** There are three ways across the domain border:
  `DirectServerLinks` (in-process, for tests, without any authentication),
  `WebSocketServerLinks` and `TcpServerLinks` (both with TLS and dialback under
  XEP-0220). What is missing: DNSSEC — the SRV resolution is unauthenticated,
  and where it replaces the list of far sides in the dialback check, the root
  of trust moves from the operator into the DNS. Besides: SASL EXTERNAL exists
  only over TCP, not over WebSocket, and `id-on-xmppAddr` in the certificate is
  not read. The TCP way is checked in both directions against two foreign
  servers; the WebSocket way stays limited to instances of this server.
- **Stream resumption stands** (XEP-0198 section 5). The server promises the
  resumption (`<enabled id='…' resume='true'/>`, the id from the random
  generator), keeps a broken stream together with its counters and unsent
  stanzas, goes on delivering to it and puts off its `unavailable` presence
  until the deadline (`ResumptionTimeout`, default 60 s) runs out. A
  `<resume/>` is accepted only from a stream logged in to the same account —
  the id alone identifies nobody. An orderly sign-off (`<close/>`) is not kept.
  Keeping is independent of the presence: the promise belongs to the stream, so
  an invisible client keeps it.
  **The refusal names a state only where there is one to name:** an `h` stands
  in the `<failed/>` exactly when the expired stream still lies there and
  belongs to the account asking. An unknown id gets no `h` — nothing is
  guessed — and a foreign one all the less: the number would betray that this
  stream exists and how much has run over it (see D49).
- ~~**Error handling only on demand.** Apart from the switches above the server
  produces no stanza errors.~~ Overtaken: it produces them by itself where the
  RFCs demand it — `<bad-request/>` for an unknown IQ type,
  `<service-unavailable/>` for an undeliverable recipient and for a
  `groupchat` to an account, `<remote-server-not-found/>` for an unreachable
  domain, `<item-not-found/>` for an unknown disco node and
  `<jid-malformed/>` for a `to` that is no JID (D51). The switches are there
  to reach the *other* error paths. Unknown IQs still get a blanket
  `<service-unavailable/>` instead of a distinction by cause.

### Cryptographic test vectors

The implementations are computed against the published vectors, not against
themselves:

| Source | What is checked | Result |
|--------|------------------|----------|
| RFC 5802 §5 | SCRAM-SHA-1: client-first, ClientProof, ServerSignature | ✅ reproduced exactly |
| RFC 7677 §3 | SCRAM-SHA-256: client-first, ClientProof, ServerSignature | ✅ reproduced exactly |
| XEP-0115 §5.2 | Verification string `QgayPKawpkPSDYmwT/WM94uAlu0=` | ✅ reproduced exactly |
| XEP-0115 §5.3 | Verification string `q07IKJEyjvHSyhy//CH0CxmKi8w=` (two languages, one data form) | ✅ reproduced exactly |
| RFC 4013 §3 | SASLprep example table, all seven rows | ✅ reproduced exactly |
| RFC 7622 §3.5 | JID example tables: 15 valid, 8 invalid addresses | ✅ reproduced (exception: example 18, see above) |
| RFC 3492 §7.1 | Punycode: eleven examples in eight scripts | ✅ reproduced exactly, in both directions |
| RFC 3454 appendix A–D | The StringPrep tables themselves | ✅ generated from the RFC by `libs/Ratatoskr/tools/stringprep/generate.py`, not copied out |
| Unicode `DerivedBidiClass.txt` | The bidi classes for RFC 5893 | ✅ generated from the Unicode file by `libs/Ratatoskr/tools/unicode/generate-bidiclass.py` (15.1.0, 764 ranges) |
| XEP-0220 §2.1.1 | Dialback key `b4835385…d23df3` | ✅ reproduced exactly |

With that, Hi/PBKDF2, ClientKey, StoredKey, AuthMessage, ClientSignature, the
XOR combination and the server signature check are covered together.

The dialback vector paid off particularly well in doing so: `SHA256(Secret)`
goes into the HMAC as a **hex string**, not as raw bytes, and the domains stand
in the order target before sender. Both obvious counter-readings yield a key
that is consistent in itself and wrong — two servers deciding differently would
never come together, without either of them making a mistake it could see
itself.

The work on the vectors uncovered two defects that have been fixed since. Both
tests stay standing as regression tests — that they take hold is shown by a
cross-check: with the fix turned back, exactly these two fail:

- `IterationCountFollowingNonceWithPadding_IsParsedCorrectly` — `ExtractValue`
  searched with the unanchored pattern `{key}=([^,]+)`. If the combined nonce
  ends on `i==`, the search for the iteration count hit that occurrence and
  yielded `"="`; `Int32.Parse` then threw a `FormatException` instead of an
  `AuthenticationException`. The pattern is now anchored to `(?:^|,){key}=`.
- `Features_AreSortedByOctetOrder` — XEP-0115 §5.1 demands octet order,
  `Order()` sorted in a culture-dependent way (`'a'` before `'B'` instead of
  `'B'` before `'a'`). For the current feature list both orders happen to
  coincide, so the official vector alone did not uncover the mistake. Now
  `Order(StringComparer.Ordinal)`.

The same class of mistake sat in the sorting of the identities and is fixed and
covered by `Identities_AreSortedByOctetOrderIncludingName` as well: what is
sorted now is octet by octet over exactly the string
`category/type/xml:lang/name` that goes into the hash as well — before, the
sorting ran only over `category/type`, so that with an equal prefix the order
of insertion stayed. The `xml:lang` place stays empty, because `DiscoIdentity`
carries no `xml:lang`.

To nail the client nonce down, `SCRAMAuthenticator` carries an `internal`
property `FixedClientNonce`; without it the AuthMessage and the proof could not
be reproduced. It is made visible over `InternalsVisibleTo` in
`Ratatoskr.csproj`.

## Known limitations

Which of these are tackled in what order stands in the
[work plan](WORKPLAN.md).

### Architecture
- **Our own extended details are switchable and off by default.**
  `DiscoManager.LocalForms` starts empty. What stands there every contact
  learns unasked — software, version and operating system are exactly the
  details a device can be recognised by. Whoever wants to publish them:

  ```csharp
  client.Connection.Disco!.LocalForms.Add(
      DiscoForm.SoftwareInfo(Software: "XMPPConsole", SoftwareVersion: "0.1"));
  ```

  The content goes into the announced `ver` value. It can therefore be changed
  only together with a new presence — in the time in between the client
  announces a hash its answer no longer yields, and a far side that recomputes
  under XEP-0115 §5.4 discards the information (rightly) as unproven.
- ~~**Log output and console UI overlap.**~~ Fixed: everything that goes to
  the console runs over `ConsoleUI/ConsoleOutput` — events, system notices and
  the log over `ConsoleOutputLoggerProvider`. The line begun gives way, the
  output appears, the prompt stands there again, and **one lock** keeps two
  simultaneous outputs apart (D58).
- **XEP-0198 is on by default, resumption included.** The counting is checked
  against Prosody 13: after a complete session setup both sides report the same
  state, and exactly on the counter — not merely "the queue ran empty", which
  an `h` that was too large would bring about as well. After a break the client
  ties on to the old stream before the resource binding: the full JID stays,
  what arrived during the disturbance is handed in, and the contacts see no
  disappearance. If it does not work — deadline run out, id unknown — it binds
  anew; if the refusal names a state in doing so (`<failed h='…'/>`), the same
  holds up to there as with an `<a h='…'/>`: processed is processed, and lost
  is only what was open beyond that. Checked against Prosody 13
  (`mod_smacks`) and ejabberd 24.12 (`mod_stream_mgmt`) - both behave the same
  here.
- ~~The content namespace travels along in one direction only.~~ Fixed: every
  stanza to a client now carries `jabber:client`, every one across the domain
  border `jabber:server` (RFC 6120 §4.8.1, RFC 7395 §3.3.3). Before, the server
  sent its clients **no** namespace at all and passed foreign things through
  unchanged as `jabber:server`.

## End-to-end encryption (OMEMO, XEP-0384)

In the console:

```
/omemo on                        switch on
/omemo on <jid> <text>           send encrypted
/omemo fingerprints              show the own and the known ones (alias: fp)
/omemo trust <jid> <device>      confirm a device
/omemo distrust <jid> <device>   refuse a device
```

Built in seven stages (D62–D68): crypto building blocks against published test
vectors, X3DH, double ratchet, wire format together with the SCE envelope, PEP
distribution, session store and the wiring.

**What was decided in doing so, and why:**

- **A device there is no bundle for is skipped — and named.** Not to send would
  make a human being unreachable through a single broken device; to send
  unencrypted would be the worst answer, because the sender then believes they
  have encrypted. `SendEncryptedMessageAsync` therefore returns an `OmemoSent`
  — the message id, the skipped devices with their reason, and `Readable`.
  **The last of those is kept apart from an empty skip list on purpose:** one
  device of four missing is a message that arrived, none of three is a message
  that went out and nobody can open, and that is what writing to somebody who
  does not do OMEMO at all looks like. The console reports the two differently
- **Without OMEMO switched on it throws**, it does not send unencrypted
- **Blind trust before verification** as the default (`TrustNewDevicesBlindly`).
  A procedure that demands a fingerprint comparison before the first message is
  not used — and unused encryption protects nobody. Whoever has compared once
  notices every later change
- **A changed IdentityKey stops the message.** A device newly set up and an
  attacker cannot be told apart from the outside; that is no decision a program
  can make
- The fingerprint is shown in groups of eight, so that a human being does not
  lose their place when comparing

### The limits, expressly

- **Checked against the reference implementation, not against a real client.**
  Since D69 python-omemo (Syndace) runs along as a far side — the same version
  `urn:xmpp:omemo:2` — and in both directions: it accepts our bundle (and
  checks our signature in doing so), we read its messages, it reads ours. With
  that, the bundle format, X3DH, the beginning of the ratchet and the wire
  format are shown **against foreign code**, and since D112 and D152 the course
  of a session past its first message as well. What stays unshown are the SCE
  envelope, the `<encrypted/>` element and the PEP nodes — and a real client over
  a real connection not at all: Conversations, Dino and Gajim mostly still speak
  OMEMO 0.3.0, which Ratatoskr can do since `4b46eb7`, but which nothing here
  checks yet. See [the oracle](XMPPConformanceTests/XEPs/Oracle/README.md)
- **The session store is not encrypted.** It holds the secret IdentityKey, all
  the PreKeys and every chain key; whoever reads the file reads the
  conversations along with it. It belongs in a place only this user can get to
- **The point arithmetic for XEdDSA is not hardened against timing.** For a
  client on the device of its user that is the right order of worries; for a
  server it would be the wrong one
- ~~No group encryption~~ **Since D125**, and the addressing problem it used to
  stand on is worth keeping in view: OMEMO encrypts to the devices of a *bare
  JID*, and a room hands out occupant addresses. So a room can carry it only
  when it is **non-anonymous** (`muc#roomconfig_whois = anyone`), and a
  semi-anonymous room — every service's default — is refused rather than
  improvised around. **Refused for a moderator too**, which D127
  had to correct: a semi-anonymous room names everybody to its moderators, so
  one of them can encrypt while nobody else in the room can attribute the
  message, let alone read it — the sender sees a lock and the room sees
  silence. Found by running it, not by a test: every round configures the room
  before anybody talks, so none of them stood in the case an ordinary room
  starts in. A room that stops naming people while one is in it is refused as
  well, checked against both services since D155. One occupant whose real
  address is unknown stops the whole message, which is the opposite of the rule
  for one unreachable *device*: a device is invisible and a person standing in the room is not. **What keeps a
  lying room service out is XEP-0420**, not the addressing: the sender writes
  their own address inside the encryption, so a service that puts its own
  account behind a nickname produces a message that does not decrypt rather than
  one that decrypts as the wrong person. What it does not stop is the service
  adding an occupant — in a room, the service decides who is in the conversation
- **The Signed PreKey is rotated when OMEMO is switched on, not on a clock.**
  Once it is older than `SignedPreKeyMaxAge` (seven days by default) the next
  start replaces it; a client that runs for a month without a restart rotates
  once, at the end of that month
- **Two senders beginning with the same absent device can still collide.** Since
  D153 the prekey is drawn at random, so two of them meet once in a hundred
  times rather than always; what the one read second writes is lost until the
  other side writes to them
- **After two first messages have crossed, a client that keeps one session can
  miss something**, until something arrives from it. python-omemo answers a key
  exchange at once, so the gap there is one round trip (D153)
- What was sent encrypted **while nobody was connected** is read on return,
  against Prosody and ejabberd alike, provided the keys are in hand before
  connecting (`UseOmemo`, D151)

### Feature scope
- ~~No Multi-User Chat (XEP-0045)~~ The visiting and moderating halves since
  D116 and D117
- ~~No Message Archive Management (XEP-0313)~~ The asking half since D118
- **OMEMO (XEP-0384) is finished** — seven stages, D62 to D68. See the section
  of its own above. Checked against python-omemo since D69, and against no real
  client over a real connection — see the limits there
- ~~No HTTP File Upload (XEP-0363)~~ The asking half since D119 and the serving
  half since D120 — the latter in the **test server**, where it belongs: handing
  out slots and taking files is a service, not a client. The client does not
  serve and is not meant to
- ~~No Client State Indication (XEP-0352)~~ Implemented in D61, on both
  sides — see the table above
- No Flexible Offline Message Retrieval (XEP-0013) — the store comes out in
  full on login and cannot be looked at or fetched from one by one.
  Deliberately so: the XSF lists XEP-0013 as *deprecated* (see D37)
- ~~The client does not read the XEP-0203 stamp; a message handed in late
  appears with the time it was received, although the server reports the
  delay~~
  Fixed in D59: it appears with a date and the note "(handed in late)"
- **No TCP transport** — the client speaks XMPP over WebSocket (RFC 7395)
  alone. The factory method `CreateTcp`, which created a `tcp://` URI and was
  without function in doing so, has been removed: a public method that cannot
  work is worse than none. A real TCP transport stands under "optional" (see
  [WORKPLAN.md](WORKPLAN.md), D48): Prosody, ejabberd and the test server
  offer WebSocket, so nobody misses it — the building blocks
  (`XmlStreamSplitter`, STARTTLS) already exist on the S2S side.

### Unused API surface

**Currently none.** The list stood here for as long as there was one and was
worked off in D57 — every entry either used or struck:

| Member | Decision |
|--------|--------------|
| `RosterStanzaBuilder.GetRoster` | **used** — `XMPPConnection` put the same request together by hand right next to it |
| `RosterStanzaBuilder.Unsubscribe` | **used** — over the new `CancelSubscriptionAsync`, the fourth transition from RFC 6121 §3 |
| `DiscoInfo.HasFeature` | **used** — by a test that put the question past the feature list before |
| `MessageReceipt` | struck — the type documented itself that it is created nowhere |
| `ReceiptTracker.GetTimedOutMessages` | struck — there is no deadline that could run out |
| `PubSubManager.OnSubscriptionResult` | struck — never raised, and the only warning of the build |
| `PubSubBuilder.Retract` / `DiscoverNodes` | struck — two building blocks without a caller, restorable in an afternoon |
| `DiscoInfo.Supports*` (five of them) | struck — shortcuts for `HasFeature` with a built-in namespace |
| `CarbonManager.DisableIq` | struck — the client switches carbons on during the setup and offers no switch |
| `StreamManagementManager.ResumeAsync`, `GetUnackedStanzas`, `OnStanzasLost` | **was out of date** — all three have long been in use |

The last row is the reason why such a list should not be a permanent
institution: **it goes out of date in the wrong direction** and claims
unchecked what has been checked in the meantime. The same held already for
`EntityCapsManager.GetCachedInfo`, which stood here while
`CapsExchangeTests` had long been checking over it.

## License

Apache License, Version 2.0 — see [LICENSE](LICENSE).

Copyright (c) 2010-2026 GraphDefined GmbH &lt;achim.friedland@graphdefined.com&gt;
