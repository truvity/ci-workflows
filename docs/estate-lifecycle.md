# A repository in the truvity estate — birth to autopilot

The end-to-end path every estate repository follows, with each step
linking the system that owns it. When all steps are done, the repo
maintains itself: dependencies update, releases cut, and deployments
promote with zero human steps.

The three systems, and where their docs live:

| System | Owns | Docs |
| --- | --- | --- |
| [github-structure](https://github.com/truvity/github-structure) | What the repo IS: settings, protection, rulesets, teams, Apps | `docs/{registry,safety,adoption,doctrine}.md` |
| ci-workflows (this repo) | What the repo DOES on push/PR/schedule: check, release, auto-release — and, for the whole estate at once, renovate and version parity | `docs/` here |
| [ci-plane](https://github.com/truvity/ci-plane) | Where CI RUNS: self-hosted runners and the remote BuildKit builders | `docs/{architecture,day-1-install,day-2-operations}.md` |
| [ci-cache](https://github.com/truvity/ci-cache) | The cache engine and the go-cache-plugin client releases (archived; the `setup-cache` action that wires a job lives in ci-actions) | `docs/` there |

What every public component repository must look like is not in any of
the three: it is the component contract, in
[truvity/policy](https://github.com/truvity/policy/blob/master/docs/contracts/component.md).

## 1. Birth — declare the repo

Add a row to the github-structure registry, which each estate keeps in
its own private configuration repository, and deploy. Profile decides
everything defaultable; a public repo that releases artifacts also
declares its tag ruleset:

```yaml
my-repo:
  profile: public
  description: >-
    One sentence, shown on GitHub.
  tag_rulesets:
    - name: release-tags
      pattern: refs/tags/v*
      bypass_teams: [role-runner-release]
      bypass_apps: [123456]    # the tagging App's id — the auto-release bot
```

The engine creates the repo, protection, and rulesets; preflight and
drift keep them honest. Naming and artifact rules (image names, chart
versions, the CHANGELOG): the component contract.

## 2. CI — adopt the shared workflows

Thin callers, pinned by SHA with the version in a comment (renovate
keeps the pin current; a drifting pin is a defect):

- `ci.yaml` → `check.yaml` — the one required context, running your
  Justfile recipes on the self-hosted runner pool
- `security.yaml` → `check.yaml` (daily schedule, non-blocking scans)

That is the whole list. **Dependency updates and version parity are not
callers at all**: they run as one job per estate from one caller
repository (`docs/fleet.md`), and a repository opts in by being enrolled
there and carrying a `renovate.json` and a `devbox.json`, plus the
required `check`. What that job does to a Go repository's toolchain
triple is `docs/devbox-update.md`; how the renovate engine itself is
run is `docs/renovate.md`.

`node-cache` defaults to `true` in `check.yaml` and `integration.yaml`
(no need to pass it): on a self-hosted runner the job probes the
CI plane's in-cluster npm read-through cache and points npm/yarn at it
when it answers. A down cache degrades the job to *slow* (direct npmjs
with a warning), never to *broken*. GitHub-hosted runners skip the probe,
and `integration.yaml` caches `.yarn/cache` only when a root `yarn.lock`
exists, so the default is a no-op for non-Node repositories. Pass
`node-cache: false` to opt out.

The **caches are wired by
[truvity/ci-actions](https://github.com/truvity/ci-actions)'
`setup-cache`**, not here.
`setup-devbox` calls that nested action, which reads the
tree (`go.mod`, `devbox.json`, `yarn.lock`, `.moon/`, Gradle files) and
wires each build system it finds; a repository never names that action
itself. For Go, that is the build cache through `go-cache-plugin`, which
talks to the bucket with the runner's own identity. The action fails
open: on a GitHub-hosted runner, with no bucket, or with a client binary
missing, it wires nothing, says why, and the job runs uncached. What it
wires, and why, is in its
[`action.yaml`](https://github.com/truvity/ci-actions/blob/master/setup-cache/action.yaml);
the Go side is the archived
[ci-cache](https://github.com/truvity/ci-cache)'s
[`docs/clients/go.md`](https://github.com/truvity/ci-cache/blob/master/docs/clients/go.md).

What stays here is **which jobs get a cache at all**, and that is the
caller's decision. `go-cache-bucket` and `go-cache-region` come from the
caller, from its own org variables, and the shared workflow reads
neither on its behalf. A caller decides **per workflow** whether a Go
cache applies: a repository's `ci.yaml` passes one and its
`security.yaml` passes none. A fallback to the org variable inside the
reusable workflow once took that decision away and handed a security
workflow a cache it had declined, on a GitHub-hosted runner that could
reach neither the binary nor the bucket, so the job failed outright.
In `check.yaml`, `go-cache-endpoint` and `go-cache-path-style`, which
only describe *how* to reach a bucket the caller already chose, do fall
back to the caller's `vars.CI_GOCACHE_S3_ENDPOINT` and
`vars.CI_GOCACHE_S3_PATH_STYLE`.

**A cache of the caller's own.** A build tool that keeps a cache on the
runner and that no cache above covers (Gradle's `~/.gradle/caches` is the
usual one) is kept with `cache-paths`, one path per line, and named by
`cache-key-files`, one glob per line (the usual lockfiles when empty). Each
recipe job restores it after `setup-devbox`, saves it after the recipe when
the exact key was missing, and keys it on the OS, the architecture, the
recipe and the hash of those files. It uses the same bucket inputs as the Go
cache, so a caller passes it only from a job that may use the CI plane's
caches, and a job on a runner that must not read them passes none:

```yaml
    with:
      go-cache-bucket: ${{ vars.CI_GOCACHE_S3_BUCKET }}
      go-cache-region: ${{ vars.CI_GOCACHE_S3_REGION }}
      cache-paths: ~/.gradle/caches
      cache-key-files: |
        api/gradle.lockfile
        api/**/*.gradle*
```

`integration.yaml` takes the same two inputs: each lane restores before its
build and saves at the end of the job, and the kind tier uses GitHub's cache.
An npm project keeps its download cache the same way (`cache-paths: ~/.npm`).

**Gradle, Node and other runtimes.** `check.yaml` and `integration.yaml` pass
`maven-registry` and `gradle-build-cache` on to `setup-devbox`, which probes
each address and writes the Gradle init script (ci-actions' README, "Gradle
caches"). A build that needs a UTF-8 locale sets it itself: in `check.yaml`
with `env-json: '{"LANG":"C.UTF-8","LC_ALL":"C.UTF-8"}'`, in an integration
lane in the command (`env LANG=C.UTF-8 LC_ALL=C.UTF-8 devbox run -- …`). A
memory-hungry recipe or lane names its size in `runner-sizes`.

`goproxy` falls back to the caller's `vars.CI_GOPROXY` when the input is
empty (a reusable workflow reads the calling repository's configuration
variables), so callers need not pass it. Do not pin `GOPROXY` in a
repository's `devbox.json` `env` block: `devbox run` re-applies that
block over the job environment and the CI proxy is silently bypassed.
`setup-devbox` warns when it finds one.

**A runner can override the cache addresses.** `CI_GOPROXY`,
`CI_NPM_REGISTRY`, `CI_BAZEL_REMOTE_CACHE` and `CI_REMOTE_BUILDERS` are
organisation-wide, one value for every runner. A runner pool that reaches
the same services by other names (a container-task pool going through a
private gateway, where a Kubernetes pod uses in-cluster names) exports its
own value in the runner's process environment, and that wins:
`CI_RUNNER_GOPROXY`, `CI_RUNNER_NPM_REGISTRY`,
`CI_RUNNER_BAZEL_REMOTE_CACHE` and `CI_RUNNER_REMOTE_BUILDERS` (same
format as the input). Precedence: runner environment, then the input, then
the organisation variable, then the legacy default. The `setup-devbox` and
`setup-remote-builders` actions of truvity/ci-actions apply it for GOPROXY,
bazel-remote and the builders; the npm step and the "Plan the remote
builders" step of `check`, `integration`, `release-private` and
`renovate-fleet` apply it for the registry and the builders; `renovate-fleet`
also for its own GOPROXY probe. Each step logs which source won, never a
credential. With no `CI_RUNNER_*` set, nothing changes. The override picks
WHICH nodes the builders are; whether a job uses builders at all stays the
caller's choice (a non-empty `remote-builders`).

## 3. Release — one tag, every artifact

`release.yaml` → `release-public.yaml`: goreleaser builds binaries and
ko images (nested `ghcr.io/truvity/<repo>/<role>` — set `ko-docker-repo`
explicitly; ko's `repositories:` key is inert), charts are packaged and
pushed **deterministically via helmctl** to `ghcr.io/truvity/charts/*`
(identical content ⇒ identical digest). The git tag is the sole version
authority; committed chart `version` and `appVersion` stay `0.0.0`
(the component contract's C1).

A CLI other repositories install through devbox names its goreleaser
archive id in `nix-flakes`. The release then carries
`<id>_<version>_nix-flake.tar.gz`, a flake that fetches that release's
archives by sha256 (linux amd64/arm64, darwin arm64). A consumer adds the
asset URL with `#<id>` to its devbox.json, and devbox.lock pins it:

```json
"https://github.com/truvity/sluis/releases/download/v1.74.0/sluisctl_1.74.0_nix-flake.tar.gz#sluisctl": ""
```

## 4. Promotion — pull, never push

The repo never opens deployment PRs. Consumers (the estate's deployment
repository) carry a renovate-annotated pin per artifact; renovate sees
the new release, opens the pin PR, automerges it behind render+golden
gates, and ArgoCD rolls. The pin PR is the deploy record.

## 5. Autopilot — arm auto-release

`auto-release.yaml` → the shared auto-release: weekly, the
ci-automation App cuts the next patch tag when renovate's automerged
bumps have moved master past the latest release. Prerequisites, all
declared, none hand-set:

1. the tag ruleset carries the App in `bypass_apps` (step 1)
2. the repo can get a token of that App — see below
3. `vars.AUTO_RELEASE == "true"` — the deliberate arming act, plus the
   token inputs the caller passes (`ACCESS_ROSTER_ISSUER` and the App's
   catalogue id, or the App id and its key)

**An unarmed caller fails; it does not skip.** The caller passes
`auto-release: ${{ vars.AUTO_RELEASE }}` and carries no `if:` of its own.
The workflow's `preflight` then decides:

| `auto-release` | the run |
|---|---|
| `true` | checks the token inputs, naming every missing one, and tags |
| `false` | opted out on purpose: a notice, green, no tag |
| anything else, the empty value of an unset variable included | **red**, naming what is missing |

A caller that guards the job with its own `if:` on these variables turns
every missing piece into a skipped job, and a skipped job is green: a
repository whose arming never arrived looks healthy and never releases.
That is why the guard moved into the workflow. A repository that has the
caller but is not meant to release yet sets `AUTO_RELEASE` to `false`.
Leaving the input out (its default, `caller-guarded`) keeps the old
contract, for callers that have not moved yet.

Two pushes to the default branch release at once instead of waiting for
the batch: a merged `security`-labelled PR, and a hand-written
conventional `fix:` / `fix(scope):` / `fix!:`. Everything else (renovate
PRs including `fix(deps)`, `feat`, `chore`, `docs`, reverts) waits for
the weekly batch. Rules for the fix lane:

- **The PR title is the source of truth**, the text a squash merge writes
  and a reviewer read. A conventional title decides alone: `fix:` over
  `feat:` commits releases, `feat:` over a `fix:` commit batches.
- A title with no conventional prefix defers to the PR's commits, and any
  one being a fix releases (a rebase merge of several commits).
- Renovate is recognised by a Bot login containing `renovate`, or the
  preset's `dependencies` label. It never takes the fix lane.
- `Revert "fix: ..."` and `revert:` are not fixes and batch.
- The bump is still one patch, including for `fix!:`; a major stays a
  human's tag.
- A push with no PR (direct) is judged on the head commit's subject.

Stagger the caller's cron: repos tagging in the same minute produce
downstream pin PRs that race each other's rebases.

### Where the tagging token comes from

`token-source`, the same input the [fleet workflows](fleet.md#where-the-tokens-come-from)
take:

| `token-source` | the caller passes | the job |
|---|---|---|
| `app-key` (the input's default) | `app-id`, and the App's private key as the `CI_AUTOMATION_PRIVATE_KEY` secret | mints with `actions/create-github-app-token` |
| `access-roster` | `access-roster-issuer` and `github-app` (the App's catalogue id); no secret | exchanges its own GitHub OIDC token at the issuer for an installation token, via the [access-roster action](https://github.com/truvity/access-roster) |

**Which one to choose.** `access-roster` if you run an issuer: the
repository holds nothing, so there is no key to scope to it, rotate, or
leak, and the issuer's grants decide what the token may do. `app-key` if
you do not — a single-operator estate with no issuer has nowhere to
exchange a token, and a key in one organisation secret is an honest
answer to that.

`app-key` is the input's default for the second case, and defaults are
not recommendations: **choosing nothing is choosing the path that needs
a key.** Set `token-source` explicitly and the question stops being
implicit. A caller that names `app-key` without the secret fails in
preflight, by name, rather than at the tag push.

The estate this library was built in runs `access-roster` everywhere and
has held no `CI_AUTOMATION_PRIVATE_KEY` since 2026-09-20, when the
key-held App was retired. So the rows above describe two supported
paths, not one live one and one aspiration — but if you are reading this
to copy what that estate does, copy the second row.

```yaml
# .github/workflows/auto-release.yaml — no key anywhere
permissions:
  contents: read
  id-token: write          # the exchange needs it
jobs:
  tag:
    uses: truvity/ci-workflows/.github/workflows/auto-release.yaml@<sha> # vX.Y.Z
    with:
      auto-release: ${{ vars.AUTO_RELEASE }}
      token-source: access-roster
      access-roster-issuer: https://access.example
      github-app: ci-automation
```

The jobs run on a GitHub-hosted runner unless the caller passes `runner:`
(a private repository on an estate runner passes its label). The runner
needs `gh`, which the release step calls.

With `access-roster` there is no key in the repository, in an
organisation secret, or in an entitlement list: the issuer holds the App
and its grants decide which **job** may have a token of it. The token
this job asks for is **one repository — its own — with `contents: write`
and `pull_requests: read`**: enough to push the tag and to read the
merged PR's labels, title and commits for the release gate, and nothing else. The grant
pins the job's identity: the repository, `refs/heads/master`, the event,
this repository's `auto-release.yaml` as `job_workflow_ref` at any
commit, and the caller's own file as `workflow_ref`.

Two things change with the source and are easy to miss:

- **`id-token: write` in the caller.** A called workflow can only narrow
  what its caller grants. The `app-key` job does not ask for it, so
  callers that stay on keys need no edit — but a caller switching source
  and forgetting the permission fails at job start.
- **A different App, so a different `bypass_apps` id.** The issuer's App
  is not the key-held one; the v* tag ruleset must carry the new App's
  id (step 1) before the first tag push, or the push is rejected.

After step 5 the loop is closed: a dependency bump lands, merges
itself, releases itself, and deploys itself — and every link in that
chain is a reviewable record (renovate PR, tag, release, pin PR).
