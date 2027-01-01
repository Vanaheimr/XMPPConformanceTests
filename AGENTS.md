# Working on XMPPConformanceTests

This suite checks [Ratatoskr](https://github.com/Vanaheimr/Ratatoskr), an XMPP
client and server for .NET, against implementations nobody here wrote: Prosody,
ejabberd, python-omemo, slixmpp and pyca `cryptography`. The RFCs and XEPs
decide what is correct, not this code and not a single peer.

Use English for code, comments, documentation and commit messages.

## Find the right place

| What | Where |
| --- | --- |
| Checks against Prosody and ejabberd | `XMPPConformanceTests/Federation/`, `StreamManagement/`, `XEPs/` |
| Checks against the Python references | `XMPPConformanceTests/XEPs/*OracleTests.cs`, scripts in `XEPs/Oracle/` |
| Categories, probes, access to WSL | `XMPPConformanceTests/Infrastructure/` |
| Setup of the two servers | `tools/prosody/setup.sh`, `tools/ejabberd/setup.sh` |
| The issue a red nightly opens | `tools/nightly/report.sh` |
| The protocol itself, with its own tests | `libs/Ratatoskr/`, a repository of its own |
| What is supported, and the known limits | [README.md](README.md) |
| Every decision so far, and why (D1, D2, …) | [WORKPLAN.md](WORKPLAN.md), very long: search it, do not read it whole |

A test that needs no foreign implementation belongs in Ratatoskr, not here.

A check that both servers have to pass stands once, in an abstract
`AForeignPeer…Tests` class. The `Prosody…` and `Ejabberd…` classes hold only
what is peculiar to one of them.

## Get and build

You need the .NET 11 SDK.

```sh
git submodule update --init
dotnet build XMPPConformanceTests/XMPPConformanceTests.csproj
```

- **Never init the submodules recursively.** XMPPConsole and XMPPWebApp carry
  their own copies of the libraries, and a second Ratatoskr in this tree is the
  wrong one to build against.
- Building `XMPPConformanceTests.slnx` also needs npm, for the frontend of
  XMPPWebApp. The project above does not.
- Build output goes to `build/windows` or `build/linux`, not to `bin/`.

## Test

Without any far side, only two tests can run. They check that the build fits
together and say nothing about conformance:

```sh
dotnet test XMPPConformanceTests/XMPPConformanceTests.csproj --filter "TestCategory!=WSL"
```

For the real run, set up the far sides on Debian 13 (WSL on a Windows machine).
No root is needed. The two servers have to be running, so repeat their setup
after a restart of WSL:

```sh
bash tools/prosody/setup.sh
bash tools/ejabberd/setup.sh
python3 XMPPConformanceTests/XEPs/Oracle/fetch_oracle.py /tmp/omemo-oracle/lib

export JABBER_PROSODY_CERTS="$HOME/prosody-test/certs"
export JABBER_EJABBERD_CERTS="$HOME/ejabberd-test/certs"
dotnet test XMPPConformanceTests/XMPPConformanceTests.csproj
```

From Windows, the two variables point at
`\\wsl.localhost\Debian\home\<user>\prosody-test\certs` and
`…\ejabberd-test\certs`.

- **Read the number of skipped tests, not only the colour.** A missing far side
  skips its tests and the run stays green. On Linux nothing may be skipped. On
  Windows six are, because the servers in WSL cannot dial in to Windows. Any
  other skip means something was not measured.
- To run one part only, filter by `TestCategory=Prosody`,
  `TestCategory=ejabberd`, `TestCategory=OMEMO` or `TestCategory=Replies`.
- When a server refuses something, its log is in `~/prosody-test/prosody.log` or
  `~/ejabberd-test/logs/`.
- Repeat the setup of a server as well when its OMEMO test has become slow. Every
  run leaves devices behind, and the setup removes them (D165, D166).

## Rules to keep

- **Show that a test can fail.** Take the fix back, see exactly the expected
  tests go red, and put it in again.
- **Do not weaken a test to make it green.** First find out which side is wrong
  by reading the specification and the server's log.
- **A test sets up the state it measures.** Otherwise it measures a server's
  default, and those differ between Prosody and ejabberd.
- **Wait for a condition, not for a fixed time.** Machines under load are slow.
- **A missing far side is `Assert.Ignore` with a reason**, never a failure. Every
  test that needs one carries `[Category(TestCategories.Wsl)]` and the category
  of its peer.
- Name the version when you write down how a server behaves.
- The versions of the Python packages are pinned in `fetch_oracle.py`. Raise
  them deliberately, not in passing.
- `InternalsVisibleTo` in `Ratatoskr.csproj` names this assembly. Renaming it
  here breaks the build.
- The `JABBER_` in the two variables is an old name. Renaming them would
  silently skip every test on machines that still set the old ones.

## Submodules

- Everything under `libs/` is a repository of its own with its own rules. Read
  its `AGENTS.md` if it has one, and change it only if the task asks for it.
- A change there is committed and pushed there first. Then the new revision is
  pinned here, in the same commit as the code that needs it.
- Hermod needs TOTP.NET and Styx needs MetrologicalCBOR.NET next to it under
  `libs/`. Move them together if a build asks for something newer.

## Style

Follow the code around you: framework type names (`String`, `Int32`, `Boolean`),
aligned columns, `#region` blocks and XML documentation that says why. New C#
files start with the Apache 2.0 header of the existing ones. Shell scripts keep
LF line endings.

## Before you hand over

- If the number of tests changed, update it in [README.md](README.md) and
  `.github/workflows/nightly.yml`. New checks against the Python references are
  also described in `XMPPConformanceTests/XEPs/Oracle/README.md`.
- If something works now that did not before, find the sentence that says it is
  missing and remove it. The README has several such lists.
- Record a decision or a finding in [WORKPLAN.md](WORKPLAN.md) under the next
  free D number, before the section "Later": what was wrong, what changed, how
  it was measured. Published history is not rewritten; a correction is added.
- This repository is public. No secrets, private host names or personal data in
  code, logs or commit messages.
- Commit and push only when you are asked to.
- State which checks you ran, on which platform, with passed and skipped, and
  which you left out.
