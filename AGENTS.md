# openwrt-builds — notes for coding agents

<<<<<<< before updating
Orientation for an AI agent (or a new contributor) starting from a fresh clone.
What the project is and how to build and release it is in the
[README](README.md); the hardware mod is in
[docs/hardware-mod.md](docs/hardware-mod.md); running the deployed AP is in
[docs/operations.md](docs/operations.md). This file covers how to work here.
=======
The rules for working on this repository. Reply in the language the user
writes in; everything written into the repository is in English. The shared
rules come first; this repository's own rules, and what to read for a task,
follow below the line that closes them. [README.md](README.md) is the map of
the repository.
>>>>>>> after updating

## Ground rules

<<<<<<< before updating
- **The repo is public.** Files, commit messages, PR and issue bodies must not
  contain the owner's home-network specifics: IP addresses, hostnames
  (including the self-hosted forge's), SSIDs and keys, MAC addresses, SSH
  ports, key paths or fingerprints, or anything about other devices on that
  network. Write "the forge", "the AP", "the main router" instead.
- **Everything in files is English**: code comments, docs, commit messages,
  PR bodies — whatever language the conversation is in.
- **Install nothing on the host.** The build toolchain lives in the container
  (`Containerfile`); anything else goes in a throwaway container.
- **Device-unique data never enters git.** `firmware/` (flash dumps holding the
  unit's MAC and WiFi calibration, full-chip images) is git-ignored; keep it so.
- **Never flash or suggest official OpenWrt images or attended sysupgrade** for
  this device: the board reports the stock 4 MB compat string, and those
  images brick it.
- **Do not change the deployed AP** (config, reboot, sysupgrade) without the
  owner's explicit go-ahead. Reading its state is fine.
- Commit subjects use an area prefix — `docs:`, `ci:`, `seed:`, `config:`,
  `build:`, `scripts:`, `renovate:`, `editor:`, `repo:`, `style:` — one
  concern per commit.
- **Every push goes through `scripts/check.sh`** (a push is a publication,
  through the mirror): `git config core.hooksPath .githooks` makes git run it
  as a pre-push hook, which also scans the commits being pushed, messages
  included. A manual `./scripts/check.sh` sees only the tree. Its private scan
  patterns live in the gitignored `.secret-patterns.local`; on a machine
  without that file only the generic patterns run, so ask the owner for it
  rather than skipping the scan.

## Where things live

| Location | In git | What it holds |
|----------|:------:|---------------|
| `~/.local/share/openwrt-wr941nd/openwrt-<series>/` | no | OpenWrt build tree, one per release series, created by `scripts/build.sh`; reused until the pin, seed or `Containerfile` changes |
| `<build tree>/private-key.pem`, `public-key.pem` | no | the project's apk signing keypair; CI holds the same pair as Actions secrets |
| `firmware/router-backup/<ts>/` | no | mtd dumps of the original flash — `u-boot` and `art` are irreplaceable |
| `firmware/built/16m-<version>/` | no | build output; the FULLFLASH image only when a backup is present |
| podman image `openwrt-builder` | no | build container from `Containerfile`, rebuilt automatically when that file changes |

Copy the project keypair into the tree root before the first build when
bit-identity with CI matters (why: the README's "Reproducibility").
=======
The repository is public: it may be
mirrored, and history is forever. No secret, address, MAC, serial number,
domain, user name, person's name or absolute home path goes into a commit,
comment or document; use placeholders (`<your-forge>`, `<lan-subnet>`,
`aa:bb:cc:dd:ee:ff`, `~/…`). The values live in untracked files, which are
never printed, pasted or committed. Passwords and keys live in KeePassXC,
never in the repository or in `work/`. `scripts/check.sh` fails on anything
that looks like one; private patterns go in the untracked
`.secret-patterns.local`.
>>>>>>> after updating

## Long runs stay visible

<<<<<<< before updating
An agent's own temp directory is not on the host's filesystem, so a path
reported from there is one the user cannot open, and host-side podman cannot
mount it either — `repro-compare.sh` on a downloaded release image fails that
way. Downloads, comparison inputs and captured logs belong in `work/`: the
directory is committed, its contents are gitignored, and everything in it can
be deleted at any time. Keep secrets out of it; it is plain and unencrypted.

## Environment

From a VS Code **Flatpak** sandbox, host tools other than podman (which the
scripts handle) — ssh, ping, flashrom, the serial port — are reachable only
through `flatpak-spawn --host`, and the sandbox's `/tmp` is not the host's:
pass data on stdin or through `work/`.

## Forge topology

The setup is in the README's CI section. Here, `origin` is the Gitea with
default branch `master`; there is no `github` remote, so reach the mirror
(`MrNoname3/openwrt-builds`) through its API or web UI.

### Handling a Renovate PR

The routine is the README's "Releasing a new OpenWrt version". What it leaves
to judgement:

- **Canary status** is on GitHub, readable without a token:
  `curl -s 'https://api.github.com/repos/MrNoname3/openwrt-builds/actions/runs?branch=<branch>&per_page=3'`.
- **Read the diff.** For an Action bump, confirm the pinned SHA is the upstream
  tag's commit: `git ls-remote --tags <action repo> 'vX.Y.Z*'` (the `^{}` line
  for an annotated tag). For an OpenWrt bump, `OPENWRT_COMMIT` must be the
  `^{}` commit of the new tag in `github.com/openwrt/openwrt`.
- Only an `OPENWRT_TAG` bump gets a release (`scripts/tag-release.sh`); digest
  and Action bumps do not. Flashing is the owner's call.

### Forge gotchas

- The Gitea merge API can answer `405 Please try again later` for a while after
  another merge. Fallback: `git merge --no-ff` locally, using the message format
  of `.gitea/default_merge_message/MERGE_TEMPLATE.md`, and push. The repo has
  manual-merge autodetection enabled, so Gitea marks the PR merged within
  seconds; then delete its branch.
- A tag build runs the workflow as it is **at the tagged commit**. To change a
  published release, delete the Release on GitHub (web UI) and the tag on
  `origin`, then re-run `tag-release.sh`.
- Merge commits get mirrored to the public GitHub repo; the merge-message
  template keeps Gitea's `Reviewed-on: <forge URL>` trailer out of them.
=======
Run what takes more than a minute or two as a background task, its output
neither redirected nor filtered, so the user can follow it live and the
session can still answer; read the output when it ends. Run output is not
saved to files. Check that the task really started; a watcher reports
silence and stalls as well as the end.
>>>>>>> after updating

## Verifying images

<<<<<<< before updating
- How `scripts/repro-compare.sh` decides is in the README's "Reproducibility"
  section.
- Compare package manifests as sets: `sort` collates differently between
  environments.
- Rebuilding the same tag never brings newer packages: a release's
  `feeds.conf.default` pins every feed to a commit. Newer packages need a new
  OpenWrt release.

## Ideas not pursued yet

- A status-check bridge that reports the GitHub canary result on the Gitea PR,
  which would make Renovate automerge safe.
- A self-hosted ASU server backed by a custom ImageBuilder that knows the
  `tplink_tl-wr941-v4-16m` profile, giving the AP a real attended-sysupgrade
  path.
=======
A change passes on the outcome it is for, compared with a known-good
reference: a file against its expected contents, a service against an
answer it gives. That a command exited 0 does not show it worked; what the
user reports from a screen is a result too. Write "works" or "done" into the
repository only from such a check.

## Working files go in work/

An agent's own temp directory may not be on the host's filesystem, so a path
reported from there is one the user cannot open. Downloads, images and test
harnesses go in `work/`: the directory is committed, its contents are
gitignored, and anything in it can be deleted at any time. Secrets stay out
of it. Nothing that must last (a key, state) goes in `/tmp`; say where such a
file is. Open items, plans and dated checks go in `work/later.md`, in the
language of the conversation; never a TODO file or a plans section in the
repository. Files the work keeps needing go into the repository.

## Commits

Subject `<area>: <summary>` in lower case, body saying why. Commit as the work
goes, straight to main unless several commits belong together; push only after
the user has looked at it, unless they say otherwise. Add files by name and
read `git diff --cached --stat` before committing, so no generated file goes
in. No upstream issue or PR reference in a commit: a mirror would leave a
trace in that project. Run `scripts/check.sh` before pushing: it is exactly
what CI runs.

## Comments and documents

A comment says what the code does and why the tricky part is so, in a line or
two. A fact has one home and the others link to it: a script's header
describes the script, a document links to it rather than repeating it, and
the README stays a map.

## Scripts carry their extension

A script is `NAME.sh` or `NAME.py`, a template of one `NAME.sh.j2`, so that
the checks find it by its name; the command it is installed as may drop the
extension. A file goes without one only where something requires the bare
name: an initramfs hook, a `run-parts` directory, a file in an image's
overlay tree.

## Files the template manages

Files that say "Managed by repo-template", and this file above the line that
closes the shared rules, are overwritten by the template's next update:
change them in repo-template. This repository's own checks go in `scripts/check.sh`,
its secret-scan exceptions in `.secret-allow`.

<!-- Managed by repo-template above this line; this repository's own rules follow. -->

## This repository

Read only what the task needs:

| For | Read |
|---|---|
| What the repository is, its layout, the commands | [README.md](README.md) |
>>>>>>> after updating
