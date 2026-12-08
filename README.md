# ci-workflows

The reusable GitHub Actions workflows every repository in both Truvity
organisations calls: the merge gate, integration suites, releases,
automatic patch tags, and the estate-wide renovate and parity jobs. It
also carries the shared renovate preset, `github>truvity/ci-workflows`.

## What ships

| workflow | what it does | the caller grants | required inputs and secrets | called from |
| -- | -- | -- | -- | -- |
| [`check.yaml`](.github/workflows/check.yaml) | Runs the caller's task-runner recipes, one parallel job per recipe, after refusing self-hosted runners in a public repository (`runners`, skipped for a private caller) and untagged library pins (`pins`); opt-in `policy-conformance`; opt-in company gate (`company-kind`: `company-boundary` and `company-validate`, red for a pull request from a fork) | `contents: read`; `id-token: write` only if recipes reach AWS or Kubernetes, or with `chart-profile`; `packages: read` only for GitHub Packages | `recipes` (not for a company repository) | each repository's `ci.yaml`, and its `security.yaml` with `recipes: '["vuln"]'` |
| [`integration.yaml`](.github/workflows/integration.yaml) | Integration suites for a gemaal-shaped project, one job per lane: build, install, test, logs, uninstall. Picks a kind tier (public repositories) or the shared development cluster (private) | `contents: read`, `id-token: write` | `lanes`; `policy-version` on the kind tier; `gemaal-namespace` and the cluster inputs on the shared tier | an `integration` caller beside `ci.yaml` |
| [`release-public.yaml`](.github/workflows/release-public.yaml) | On a tag: goreleaser binaries and ko images to GHCR, then charts packaged deterministically with helmctl and pushed to `oci://ghcr.io/truvity/charts` | `contents: write`, `packages: write` | none; `charts` (names under `chart-root`, or repository-root paths containing a `/`), `ko-docker-repo`, `nix-flakes`, `sourcemaps-image` (+ `sourcemaps-dir`, `sourcemaps-app`: push a web app's source maps with smctl after goreleaser) as the repository ships them | a public repository's `release.yaml` |
| [`release-private.yaml`](.github/workflows/release-private.yaml) | On a tag: the release command with tag-scoped GitHub OIDC into an ECR account, optionally on the remote BuildKit builders, gated on the tagged commit's checks being green | `contents: read`, `id-token: write`, `checks: read` | `role-to-assume`, `ecr-registries`, `command` | a private repository's `release.yaml` |
| [`release-pkl.yaml`](.github/workflows/release-pkl.yaml) | On a tag: refuses unless the tag is `v` plus the declared version and the CHANGELOG has its heading, runs the caller's `just` recipe, checks every asset is checksummed and named for the version, publishes the GitHub Release with the assets under their exact names (resumable, never overwriting), then resolves the packages from github.com | `contents: write` | none; `package-recipe`, `output-dir`, `version-command`, `pkl-command`, `smoke-import` as the repository needs them | a public repository's `release.yaml` for Pkl packages |
| [`auto-release.yaml`](.github/workflows/auto-release.yaml) | Cuts a patch tag weekly when `master` has moved past the latest release, and at once for a merged `chore: release vX.Y.Z` pull request, a merged `security`-labelled pull request or a hand-written conventional `fix:` (renovate's never). A top CHANGELOG heading newer than the latest tag (a person's `## vX.Y.0`) is cut as exactly that version, so a minor or a major comes only from a person's heading, never from a commit prefix; the bot's own version is the next patch, first giving the CHANGELOG its `## vX.Y.Z` heading by pull request (`changelog-heading: always` forces that heading pull request for every patch, `never` opts out). It waits for green checks on the commit before it tags (`wait-for-checks`, default `"true"`; the grant needs read on `actions`, `checks` and `statuses`, and `"false"` opts out); an optional `version-bump-command` (run in devbox with `VERSION` and `TAG`) lands a version declared in files in that same pull request, before the tag | `contents: read`; `id-token: write` with `token-source: access-roster` | `token-source: access-roster` needs `access-roster-issuer` and `github-app`; `app-key` needs `app-id` and secret `CI_AUTOMATION_PRIVATE_KEY` | a repository's `auto-release.yaml`, passing `auto-release: ${{ vars.AUTO_RELEASE }}` (unarmed fails red, `false` opts out; its own `if:` on the variable is the old form) |
| [`sign-images.yaml`](.github/workflows/sign-images.yaml) | Opt-in. Signs the images a release published, by digest, with cosign (keyless) and a GitHub build-provenance attestation; fails the run on an empty list or an entry without a digest unless `require-images` is false (see [Signed images](#signed-images)) | `contents: read`, `packages: write`, `id-token: write`, `attestations: write` | none; `images` (the `images` output of `release-public`), `require-images` | a second job in a public repository's `release.yaml`, after `release-public` |
| [`pkl-fleet.yaml`](.github/workflows/pkl-fleet.yaml) | Moves every repository that consumes a Pkl contracts library to its newest release: rewrites the `PklProject` dependency URIs, runs `pkl project resolve` and the repository's `generate` recipe, opens one pull request per repository on a stable branch, auto-merge armed only for a non-breaking bump (a new 0.x minor is breaking) | `contents: read`, `id-token: write` | `estate`, `git-user`; the token inputs, or secret `RENOVATE_APP_PRIVATE_KEY`; `version` (default: latest release), `dry-run`, `source` | an estate's `ci-caller` repository, on a schedule and `workflow_dispatch` |
| [`renovate-fleet.yaml`](.github/workflows/renovate-fleet.yaml) | Renovate for a whole estate from one caller: a matrix job per enrolled repository, estate policy in the caller | `contents: read`, `id-token: write` | `estate`; the token inputs, or secrets `RENOVATE_APP_PRIVATE_KEY` (and an optional approver key) | an estate's `ci-caller` repository |
| [`parity-fleet.yaml`](.github/workflows/parity-fleet.yaml) | Version parity for a whole estate: devbox leads, the other manifests follow, one pull request per repository that moved; optionally reports caller-workflow drift | `contents: read`, `id-token: write` | `estate`, `git-user`; the token inputs, or secret `RENOVATE_APP_PRIVATE_KEY` | an estate's `ci-caller` repository |

Every input is described in full in the workflow file. The composite
steps these are built from live in
[truvity/ci-actions](https://github.com/truvity/ci-actions).

## Who it is for

Every repository in the `truvity` and `trust-form` organisations, and
anyone else who wants the same shape: a repository keeps thin caller
workflows that pin one of these by commit, and the logic lives here.
Nothing here names an account, a cluster or a hostname; each estate
passes its own as inputs and organisation variables.

## The model

A repository carries a few **thin callers**: `ci.yaml` calling
`check.yaml`, `security.yaml` calling `check.yaml` with the `vuln`
recipe on a schedule, `release.yaml` calling one of the release
workflows on a tag, and `auto-release.yaml`. Dependency updates and
version parity are **not** callers in each repository: one job per
estate runs them from that estate's `ci-caller` repository, over an
enrolment list ([docs/fleet.md](docs/fleet.md)).

**Pin the commit of a tag, never a tag or a branch.** Every repository
in both organisations executes this code, so a compromise here reaches
the whole estate, and tags move. Take the commit, not the annotated tag
object: `git rev-parse vX.Y.Z^{commit}`. `check.yaml`'s `pins` job
refuses a pin into ci-workflows or ci-actions that is not the commit of
a tag.

**The caller owns permissions.** A reusable workflow's `permissions`
block can only cap what the caller grants, never widen it, so
`check.yaml`, `integration.yaml` and `release-private.yaml` declare none,
and each caller grants what the table above lists, no more.

**A reusable workflow cannot supply a required status context.** See
[Required checks](#required-checks) below: the name a ruleset requires
is a fan-in job in the caller.

## Install and a worked example

Nothing to install. A repository with a Justfile that has `build`,
`test` and `lint` recipes adds `.github/workflows/ci.yaml`:

```yaml
name: ci
on:
  pull_request:
    branches: [master]
  push:
    branches: [master]

permissions:
  contents: read

jobs:
  recipes:
    uses: truvity/ci-workflows/.github/workflows/check.yaml@97b37fb8677c2c7c12303dc5edd9597290e45556 # v7.5.0
    with:
      recipes: '["build","test","lint"]'

  # The context the ruleset requires. Strict "success": a skipped call
  # must not hand anyone a green required check.
  check:
    needs: recipes
    if: always()
    runs-on: ubuntu-latest
    steps:
      - run: '[ "${{ needs.recipes.result }}" = "success" ]'
```

On the next pull request the checks read `recipes / runners`,
`recipes / pins`, `recipes / build`, `recipes / test`,
`recipes / lint`, and `check`. Each recipe runs inside the repository's
devbox and fails if it leaves the working tree modified. With `runner`
unset every job runs on `ubuntu-latest`, which is what a public
repository must use; a private repository passes its runner label in
`runner` (and, for measured recipes, `small-recipes`/`medium-recipes`).

To hold a component repository to the component contract as well:

```yaml
    with:
      recipes: '["build","test","lint"]'
      policy-conformance: true          # report, as warnings
      policy-conformance-strict: false  # true: fail on a broken rule
```

`policy-conformance` runs truvity/ci-actions' action of that name on a
hosted runner and prints one line per rule it evaluates (C1 to C13 and
C18). `check.yaml` pins the action to a ci-actions release.

### Required checks

GitHub reports every job of a called workflow as
`<caller job> / <its own name>`, so a ruleset asking for a bare `check`
or `integration` never sees one. It fails in the worst way: an
unsatisfiable required context is **pending**, not failing, and nothing
goes red. A private caller wedged every pull request for a day this way
with all six real checks green, after the fan-in job had been moved into
this repository, where it could only report as
`integration / integration`. So the fan-in lives in the caller, next to
the call, as in the example above.

### Git LFS at checkout

The workflows that check out the caller's repository (`check` recipe jobs,
`integration`, `release-private`, `release-public`, `release-pkl`) fetch Git
LFS objects: the input `lfs` (boolean) defaults to `true`. Without it a
repository that tracks images or other binaries in LFS builds from pointer
files. Set `lfs: false` for a repository whose LFS objects are not needed by
the job. The runner needs `git-lfs`: [grun](https://github.com/truvity/grun)'s
runner image installs it, and GitHub-hosted runners ship it. Checkouts that read only metadata
(`pins`, `policy-conformance`, the `auto-release` tag jobs), sparse
checkouts of an enrolment list, and checkouts of a different repository
(the fleet workflows) set `lfs: false` and have no input.

### Runner sizes

On the preview tier a caller passes one label, `runner:
${{ vars.CI_RUNNER_LABEL_LARGE }}`, and names the size of each job that
needs more (or less) than MEDIUM in `runner-sizes`, a JSON object from
recipe (`check`), lane (`integration`) or job (`renovate` in
`renovate-fleet`, `align` in `parity-fleet`) to size:

```yaml
with:
  recipes: '["build","lint","test"]'
  runner: ${{ vars.CI_RUNNER_LABEL_LARGE }}
  runner-sizes: '{"build":"XLARGE","lint":"LARGE"}'
```

The sizes are XSMALL, SMALL, MEDIUM, LARGE and XLARGE, plus MEDIUM_SPOT,
the MEDIUM shape on Fargate Spot (a trial, for fleet work a rerun
absorbs). A size is a name; the label for it is the caller's organisation
variable `CI_RUNNER_LABEL_<SIZE>`, so shapes and labels stay wiring in the
estate's configuration and only the mapping lives with the caller. The
`pins` job is XSMALL everywhere.

An absent or null entry means "not named". Any other value that is not
a size (a typo, `""`, `false`) is never looked up: `runs-on` treats it
as not named, and the job then fails with an error that names the recipe
or lane. That check runs on every tier, so a typo cannot hide in a caller
that is only sized on the preview tier. The fleets check once, in their
`discover` job, so a typo fails the run before any repository's job starts.

A job `runner-sizes` does not name gets its size from
[`runner-sizes.yaml`](runner-sizes.yaml): the `*` row for the recipe,
lane or job, else MEDIUM. The table names no repository. The fleets
(`renovate-fleet`, `parity-fleet`) also read an `<owner>/*` row (the
caller's owner) after their caller's `runner-sizes` and before `*`.

The sizes apply only when `runner` is one of the organisation's
`CI_RUNNER_LABEL_<SIZE>` labels. A hosted label (every public
repository), the stable tier's `CI_RUNNER_LABEL_STABLE` and any other
label are used as given, so neither the public fence nor the stable
fence depends on them. Where the organisation has no variable for the
size named, the job keeps its old runner: `small-recipes`,
`medium-recipes` (both deprecated), then `runner`. Job names, and so
required checks, do not change.

A size is memory first: a job goes up a size only when its measured peak
working set x 1.3 does not fit the smaller one (S 8, M 8, L 12, XL 20
GiB). The workflows carry rendered copies of the table's rows in
`runs-on`, because an expression cannot read a file: edit the table, run
`just runner-sizes`, and CI (`hack/runner-sizes.sh check`) refuses a bad
size, a job that does not exist, a copy that differs, a job that stops
reading `runner-sizes` first (or reads a value that is not a size), a copy
of the size list that differs, a row that names one repository, and an
`<owner>/*` row whose owner is not in the script's `ORGS` (a misspelt
owner never matches, so it would fall through to `*` unseen);
`hack/runner-sizes-cases.sh` proves each of the last refusals by breaking
a copy.

## Platform part and company part

**Platform part.** None applied from this repository: it holds workflows and a renovate preset, with no chart, stack or service. The platform runs the runners and caches these workflows run on, and the fleet workflows run from one private caller repository per estate; see [Neighbours](#neighbours) and [docs/fleet.md](docs/fleet.md).

**Company part.** A company's repositories call `check.yaml` from the caller templates in [`templates/company`](templates/company) (`config` for authored configuration, `delivery` for release pins and values) and set the repository variables the gate reads, such as `TENANT_INPUTS`, `CHART_PROFILE` and `CHART_REGISTRY`. [docs/company.md](docs/company.md) has the gate and the variables.

## Consumers

As of 2026-12-08, by reading the workflow files on the default branch of
each organisation's repositories that are not archived:

| consumer | through |
| -- | -- |
| truvity public repositories: amazon-eks-pod-identity-webhook, argocd-ecr-updater, artifacts, asg, aws-structure, cd, cnpg, edge, gemaal, github-structure, k8s, nats, observability, ocictl, pdf, policy, pulumi-pipeline, secrets, tailscale, url-shortener | `check`, `release-public`, `auto-release` (k8s also `sign-images`) |
| truvity/sluis | `check`, `integration` (kind tier), `release-public` |
| truvity/pkl-contracts | `check`, `auto-release`, `release-pkl` |
| truvity/grun | `check`, `auto-release` |
| truvity/ci-support, truvity/workstation | `check` |
| 13 private truvity repositories | `check`, `integration` (shared tier), `release-private` and `auto-release`, in different mixes |
| 23 private trust-form repositories | `check`; one also `integration` (shared tier) |
| eight private repositories of two other organisations | `check`, `release-private` and `auto-release`, in different mixes |
| five public repositories of one more account | `release-public` |
| the `ci-caller` repository of each organisation that runs the fleets | `renovate-fleet`; all but one also `parity-fleet`; truvity's also `pkl-fleet` |
| every repository that extends `github>truvity/ci-workflows` in `renovate.json` | the preset, `default.json` |

## Neighbours

- **ci-workflows → ci-actions; ci-support and grun serve the runners.**
  This repository is the only thing a caller pins.
  [ci-actions](https://github.com/truvity/ci-actions) holds the
  composite steps these workflows call; cache wiring is ci-actions'
  `setup-cache`, called from `setup-devbox`;
  [ci-support](https://github.com/truvity/ci-support) holds the caches and
  the docker and nix builders the runners use;
  [grun](https://github.com/truvity/grun) holds the runner image and runs
  runners on serverless containers. [ci-plane](https://github.com/truvity/ci-plane)
  (retired 2026-10-29) and [ci-cache](https://github.com/truvity/ci-cache)
  (archived) held the earlier runner images and the cache engine.
- **[policy](https://github.com/truvity/policy)**: the component contract
  every public repository is held to, and the `hack/kind/` box the kind
  tier of `integration.yaml` runs.
- **[github-structure](https://github.com/truvity/github-structure)**:
  what a repository *is* (settings, rulesets, required contexts); this
  repository is what it *does*.
- **[sluis](https://github.com/truvity/sluis)** (formerly access-roster):
  its issuer mints the fleet and auto-release tokens with
  `token-source: access-roster`, and its `sluisctl`
  is how a job reaches AWS and the cluster.

## Documentation

- [docs/estate-lifecycle.md](docs/estate-lifecycle.md): a repository
  from birth to autopilot. Start here when setting one up.
- [docs/tiers.md](docs/tiers.md): `integration.yaml`'s two tiers, the
  fork refusal, and why a kind lane's images stay on the runner.
- [docs/fleet.md](docs/fleet.md): `renovate-fleet` and `parity-fleet`,
  enrolment, tokens, and caller parity.
- [docs/pkl.md](docs/pkl.md): checking a repository that authors Pkl
  contracts with `check.yaml`, and `pkl-fleet`, which moves its consumers
  to each release.
- [docs/renovate.md](docs/renovate.md): running the renovate engine,
  and repositories whose pin bumps regenerate files.
- [docs/company.md](docs/company.md): a company's own repositories,
  their `check.yaml` caller templates and what the gate refuses.
- [docs/devbox.md](docs/devbox.md) and
  [docs/devbox-update.md](docs/devbox-update.md): one toolchain for
  laptops and CI, and how a Go repository's toolchain triple stays
  aligned.
- [docs/secrets.md](docs/secrets.md): a job reads its third-party
  secrets from SSM Parameter Store at run time.
- [docs/golden-renders.md](docs/golden-renders.md): golden chart
  renders, and the canonical `hack/golden.sh`.
- The component contract lives in
  [truvity/policy](https://github.com/truvity/policy/blob/master/docs/contracts/component.md).
- [CHANGELOG.md](CHANGELOG.md): every release.

## Signed images

Every public image can be signed with cosign (keyless, GitHub OIDC) and
given a GitHub build-provenance attestation, by digest, once, in
`sign-images.yaml`. It is opt-in: a reusable workflow cannot exceed the
caller's permissions, and `release-public` must keep working for callers
that grant neither `id-token` nor `attestations`. Add a second job:

```yaml
jobs:
  release:
    permissions: { contents: write, packages: write }
    uses: truvity/ci-workflows/.github/workflows/release-public.yaml@<sha>
  sign:
    needs: release
    permissions:
      contents: read
      packages: write
      id-token: write
      attestations: write
    uses: truvity/ci-workflows/.github/workflows/sign-images.yaml@<sha>
    with:
      images: ${{ needs.release.outputs.images }}
```

A failed signature fails the run. `release-public` only warns when an
image has no digest in `dist/artifacts.json` and leaves it out of `images`;
`sign-images` is strict: with `require-images` (default true) an empty list
or an entry without a `sha256:` digest fails the run, and `require-images:
false` makes `[]` a no-op. A consumer verifies a digest, never a tag. The
signer is the reusable `sign-images.yaml` in ci-workflows, not the calling
repository, so the identity regexp names that workflow's path;
`--certificate-github-workflow-repository` then ties the signature to the
calling repository, and `gh attestation verify` needs `--signer-repo` for the
same reason:

```sh
cosign verify <image>@<digest> \
  --certificate-identity-regexp '^https://github.com/truvity/ci-workflows/\.github/workflows/sign-images\.yaml@' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-github-workflow-repository truvity/<repo>
gh attestation verify oci://<image>@<digest> -R truvity/<repo> --signer-repo truvity/ci-workflows
```

Signing moves into `release-public` behind a `sign-images` input, default
true, in a later major once all callers are migrated.

## The rule that makes this repository public

**Mechanism only.** Account ids, role ARNs, registry hostnames, bucket
names, cluster names and internal DNS are caller inputs or organisation
variables, never content here. Public history cannot be unpublished, so
`hack/leak-canary.sh` enforces the rule in CI; the component repositories
vendor that script from here.

Public because a private repository's reusable workflows cannot be
called across an organisation boundary, and *internal* visibility needs
an Enterprise plan neither organisation has. Public is what lets
`trust-form` call these directly: no mirror, no sync job, no drift
check.

## Status

Used in production by both organisations. The newest version is the top
heading of [CHANGELOG.md](CHANGELOG.md) and the latest tag. GitHub
[releases](https://github.com/truvity/ci-workflows/releases) exist for some
tags only, so the release GitHub marks "Latest" can trail the newest tag;
the tags and the changelog are the complete record.

## Development

`just check` runs what CI runs on every pull request. Set up your
environment with `direnv allow`, or run `devbox run just <recipe>` to
call a recipe without direnv.

The recipes are:

- `just lint` — actionlint over every workflow.
- `just pins` — verify all pins point to release tags.
- `just runners` — verify the repository uses public runners.
- `just leak-canary` — scan for secrets and sensitive data.
- `just runner-sizes-check` — the runner-size table and its rendered copies;
  `just runner-sizes` renders them.
- `just runner-sizes-cases` — each guard of the caller's `runner-sizes`
  input, broken on a copy and expected to refuse.
- `just release-bot-cases` — each rule of the `pins` job's `release-bot`
  step, run against fixture callers and removed in turn.
- `just pkl-fleet-cases` — `pkl-fleet`'s setup-devbox gets only the job's own
  token.
- `just company-cases` — each refusal of the company inputs of `check.yaml`,
  and the job graph at default inputs.
- `just tenant-validate-cases` — the tenant validator step runs the pinned
  validator and fails a bad bundle.
- `just templates-cases` — the company caller templates hold the kits'
  substance, run on `pull_request` only, and name their recipes.
- `just check` — run all recipes (the merge gate).

`check` green is the whole merge gate: no approving review is required,
and renovate's pull requests merge themselves when it goes green. A fork
pull request needs no grant. The composite actions are changed in
ci-actions and reach here as a pin bump.

## Releasing

A release is an annotated `vX.Y.Z` tag on `master`, cut by the release
bot: [`auto-release-self.yaml`](.github/workflows/auto-release-self.yaml)
calls this repository's own `auto-release.yaml`. A change describes itself
under `## Unreleased` in [CHANGELOG.md](CHANGELOG.md), and the next patch
takes that heading. A minor or a major is a merged `chore: release vX.Y.Z`
pull request whose heading names the version. A change that makes an
existing caller's `with:` block stop working is a major. No release
workflow runs on the tag, so a tag creates no GitHub release; consumers pin
the tag's commit, and renovate moves those pins.

## Licence

MIT, as [LICENSE](LICENSE).
