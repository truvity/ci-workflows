# Changelog

Every release of truvity/ci-workflows, newest first. Pin the commit of a
tag (`git rev-parse vX.Y.Z^{commit}`), with the version in a trailing
comment. Entries from v3.0.0 to v3.13.1 are reconstructed from `git log`:
those tags have no GitHub release; v3.14.0 on do.

## v7.7.0

- **`check.yaml` and `integration.yaml` take `maven-registry` and `gradle-build-cache`.** Both pass straight to `setup-devbox`'s inputs of the same names, which until now a caller of these workflows could not set: only a runner exporting `CI_RUNNER_MAVEN_REGISTRY` or `CI_RUNNER_GRADLE_BUILD_CACHE` named the caches. Empty (the default) passes nothing on, as before. **Upgrade:** none.
- **`integration.yaml` takes `cache-paths` and `cache-key-files`**, as `check.yaml` has since v5.4.0: each lane restores the caches before its build and saves them at the end of the job (also when it failed) when the exact key was missing, for example `~/.gradle/caches` or `~/.npm`. Empty (the default), the two new steps are skipped. **Upgrade:** none.

## v7.6.0

- **`auto-release` takes `auto-release`: an unarmed repository fails instead of skipping green.** The caller passes `auto-release: ${{ vars.AUTO_RELEASE }}` and drops its own `if:`. `preflight` then decides: `true` checks the token inputs and tags; `false` opts out with a notice and a green run, no tag; anything else, the empty value of an unset variable included, fails the run with one `::error::` per missing piece (the variable, `access-roster-issuer`, `github-app`, or `app-id` and the key) and a link to docs/estate-lifecycle.md step 5. Before this, a caller that guarded the job with `if:` on its variables skipped whenever one was missing, and a skipped job is green, so a repository whose arming never arrived looked healthy and never released. The default, `caller-guarded`, keeps the old contract exactly: a caller that does not pass the input sees no change. **Upgrade:** none required. To adopt, in one change, remove the calling job's `if:` and pass `auto-release: ${{ vars.AUTO_RELEASE }}`. A repository that has the caller but should not release yet sets `AUTO_RELEASE` to `false` first, or it goes red.
- **ci-actions v4.4.0 everywhere** (was v4.3.1), `tagged-pins` included. v4.4.0 only adds the `publish-npm` composite action, which no workflow here calls; no existing action changes, so a caller sees no change. **Upgrade:** none.

## v7.5.0

- **`integration.yaml` keeps the Playwright evidence of a failed lane as a run artifact.** A new step, "Keep the failure artifact", runs `if: failure()` after the pod-log dump and uploads `test-results/` and `playwright-report/` (traces, screenshots, videos, the report) with `actions/upload-artifact`, named `integration-<lane>-failure-a<attempt>`, for 3 days. Two new inputs: `failure-artifact-paths` (globs, one per line; the default is the two Playwright directories; empty keeps nothing; a path that does not exist is ignored) and `failure-artifact-retention-days` (1 to 7, default 3; a larger number is held at 7). The step uploads only from a private or internal repository: the artifacts of a run in a public repository are readable by anyone, and a Playwright trace records request headers, so a test user's bearer token can be in it (that is the reason for the short retention, and for naming paths instead of uploading the workspace). Only the listed paths go up, never the environment, and hidden files stay out. A failed upload does not fail the job (`continue-on-error`). Requested by trust-form/wallet's intermittent `integration-wallet` timeouts. **Upgrade:** none; a caller that runs Playwright from a subdirectory sets `failure-artifact-paths` (for example `e2e/test-results/`), and one that wants no upload passes an empty string.

## v7.4.1

- **A declared release heading that skips a version fails the tag step before any tag is cut** (ci-actions v4.3.1, in `auto-release`, so every caller of the shared `auto-release.yaml`). The `tag` step took any CHANGELOG heading newer than the newest tag as it stood: `## v1.4.0` over the tag `v1.2.0` would have tagged a release that skipped `v1.3.0`, immutably for a Go module. It now accepts exactly the next release (the next patch, the next minor `X.Y+1.0`, the next major `X+1.0.0`) and otherwise fails with an error that names the heading, the newest tag and the three valid versions, before it opens a pull request or cuts a tag. A first heading below the newest tag fails the same way, except a lower patch of the newest tag's own minor (a patch tag needs no heading of its own). `## Unreleased` on top, a pre-release heading and `changelog-heading: never` are unchanged. **Upgrade:** none: on 2026-12-06 the first CHANGELOG heading of each of the 37 repositories on the release-bot list was the newest tag, the next release or a lower patch of the newest tag. A caller whose first heading is neither sees a red `tag` step until it fixes the heading.
- **ci-actions v4.3.1 everywhere** (was v4.3.0), `tagged-pins` included.

## v7.4.0

- **`check.yaml`'s `pins` job refuses a caller that reaches the shared `auto-release.yaml` in a way the release bot's grant does not match.** A new step, `release-bot`, reads the caller workflows of the checkout (`.github/workflows/*.yaml` and `*.yml`; comment lines are not read) and fails the job, with one `::error file=,line=` annotation per call, when `sha`: a `uses: truvity/ci-workflows/.github/workflows/auto-release.yaml` is not `@<40 lowercase hex>` (a branch, a tag, a short sha and a missing ref are all refused); `version`: the pin has no `# vX.Y.Z` comment beside it; or `local`: a job calls an `auto-release*` workflow by a path inside its own repository (`uses: ./.github/workflows/auto-release.yaml`). The grant matches `auto-release.yaml@*` and the issuer's `*` does not cross a `/`, while a branch, a tag or a local call all report a ref with slashes, so the exchange was refused after the run had started, with a message that does not say why (ci-workflows#314). Other local reusable-workflow calls (`./.github/workflows/candidate.yaml`) and local actions (`./tagged-pins`) are not touched. An `allow` list of `<owner/repo>:<caller file>` pairs keeps room for a deliberate self-caller; it holds `truvity/ci-actions:.github/workflows/auto-release.yaml` and not this repository's own `auto-release-self.yaml`, which now calls the shared workflow by commit. Whether the pinned commit is a release stays `tagged-pins`' job, in the step before. **Upgrade:** a caller that calls `auto-release.yaml` by commit with a version comment passes unchanged; one that does not fails `pins` once it moves to this release, and fixes it by pinning `@<sha> # vX.Y.Z` of a release. `hack/release-bot-cases.sh` runs the step as written against fixture callers, removes each rule in turn, and runs in `self-check` and `just check`.

## v7.3.1

- **This repository's own releases are cut by the release bot.** A new caller, `.github/workflows/auto-release-self.yaml`, calls this repository's own `auto-release.yaml`, pinned by commit like every other caller (a local call reports a ref with slashes, which the issuer's matcher does not accept), and exchanges its identity token at the access-roster issuer, under kernel's grant `truvity:repo-ci-workflows:auto-release`. Until now every tag here was signed and pushed by hand. Nothing changes for a caller: no input, default or pin moves, and a tag is still `vX.Y.Z` on the commit of the merged `chore: release vX.Y.Z` pull request. Hand tags stop once github's nexus moves this repository to the bot-only tag ruleset.

## v7.3.0

- **A job warns when a `go.mod` asks for a newer Go than the devbox environment provides** (ci-actions v4.3.0, in `setup-devbox`, so every job that sets up devbox: `check`, `integration`, the release workflows, the fleet workflows). It lists the `go.mod` files at the root and up to two directories down, takes each one's `toolchain` line or else its `go` directive, compares with `devbox run -- go env GOVERSION`, and warns once naming the modules and the version to pin; with the default `GOTOOLCHAIN=auto` the go command otherwise downloads that toolchain in every job and rebuilds the standard library with it (truvity/nexus: `org/go.mod` says go1.27.4 while `ci/devbox.json` pins go1.27.1; found by d2d, 2026-12-01). It only warns and never fails a job. **Upgrade:** none; a caller silences it by pinning the newer Go in its devbox.json or lowering the go.mod directive.
- **ci-actions v4.3.0 everywhere** (was v4.2.4), `tagged-pins` included.

## v7.2.5

- **A merged heading pull request releases on its own merge** (ci-actions v4.2.4, everywhere). The `auto-release` gate released at once only for a merged `chore: release vX.Y.Z`, a `fix:` or a `security` PR, so when a person merged the bot's heading PR after the run that opened it had given up (its `changelog-wait-minutes` ran out, as in a repository that needs an approval), the push run skipped the tag until Monday or a dispatch (truvity/secrets `v0.57.3`, 2026-12-01). The gate now also releases on a merged `docs(changelog): heading for the vX.Y.Z release` (full version; a Renovate-authored PR with that title still batches). **Upgrade:** none; a caller takes it by moving its pin to this release. The `auto-release.yaml` header documents it.
- **ci-actions v4.2.4 everywhere** (was v4.2.3), `tagged-pins` included.

## v7.2.4

- **ci-actions v4.2.3 everywhere** (was v4.2.2), `tagged-pins` included. `setup-devbox` now calls the current `setup-cache`: it pinned v3.6.0, so v4.2.2's nested-module Go detection never ran for a job that goes through `setup-devbox`, and truvity/nexus's own run on v7.2.3 still read `languages [nix] (detected)` (found by d2d, 2026-12-01). With v7.2.4 a repository of several Go modules and no root `go.mod` gets the go-cache-plugin and the Go build cache. **Upgrade:** none.

## v7.2.3

- **The golangci-lint cache is saved by the first run of the day, whatever its event.** v7.2.2 saved only on a push to the default branch, which never happens in a repository whose master runs do not run lint (kernel: since its CI speed-up a master push runs only the guard and `check`), so no dated cache was ever written and pull requests kept restoring the old day-less one. The save now runs when today's key is missing, from the first run of the day that reaches the lint recipe: at most one write a day per repository, plus the odd parallel first-of-day run. The key and the restore prefixes are v7.2.2's. **Upgrade:** none.
- **ci-actions v4.2.2 everywhere** (was v4.2.1), `tagged-pins` included. `setup-cache` now detects Go in a repository of nested modules (no root `go.mod`: a `go.work`, or a `go.mod` up to two directories down), so such a repository gets the go-cache-plugin and the Go build cache that it was silently denied (truvity/nexus: about 338 s per pull request of cold compiles). `company-validation` polls every 5 s by default, not 15. **Upgrade:** none.

## v7.2.2

- **The golangci-lint cache stays warm: its key carries the UTC day, and only a push to the default branch saves it.** The key was `devbox.lock` + `go.sum`, saved once when that exact key first appeared, so it went stale: kernel's lint job restored an "exact match" of 135 MB in 26 s and then ran `golangci-lint` for 166 s, redoing the analysis of every package changed since the last `go.sum` bump (2026-12-01, found by d2d). Now the key is `golangci-<os>-<devbox.lock>-<go.sum>-<yyyymmdd>`, restored from the newest cache under the same `go.sum` and then under the same toolchain; the save runs only on a push to the default branch when today's key is missing, so a repository writes at most one cache a day and a pull request never writes one (the per-commit key of v3.26.3 wrote on every run). Expected: a pull request restores master's analysis from at most a day ago and redoes only its own changes. **Upgrade:** none; the first push to the default branch after the bump writes the first dated cache, and until then the old day-less keys still match the second restore prefix.

## v7.2.1

- **ci-actions v4.2.1 everywhere** (was v4.2.0), `tagged-pins` included. It fixes a deadlock in the `auto-release` check wait: the first run waited for the queued second run of its own workflow, which a heading pull request's merge starts on the same concurrency group, and gave up at the deadline with no tag (observability `v0.118.1`, 2026-12-01). The wait now leaves out every run of its own workflow on the commit. It also drops the "remote ref does not exist" error after a heading pull request's branch was already deleted by its merge. **Upgrade:** none.

## v7.2.0

- **`auto-release` waits for green checks before it tags** (ci-actions v4.2.0). The `tag` step reads every check run and commit status on the commit it is about to tag, leaves out its own run, and polls up to `changelog-wait-minutes` until all have finished. A failed, cancelled, timed-out or `action_required` check, a failed commit status, or checks still running at the deadline: no tag, the step fails and names them, and a later run releases once the commit is green. `skipped` and `neutral` pass. New input `wait-for-checks` (default `"true"`; `"false"` tags at once). With `token-source: access-roster` the token exchange now also asks for `actions: read`, `checks: read` and `statuses: read` (unless `wait-for-checks: "false"`); a token that cannot read checks only warns and tags at once, as before. **Upgrade:** the issuer's grant for the caller's `auto-release` job must name the three reads, or the exchange is refused (a request beyond the grant is refused, not narrowed). truvity's tagger set does since the 2026-12-01 identity deploy. A caller whose App holds none of the three, the FinTech estate's `finttech-ci-automation`, passes `wait-for-checks: "false"`.
- **ci-actions v4.2.0 everywhere** (was v4.1.0), `tagged-pins` included. Nothing else a workflow here uses changes.

## v7.1.1

- **`tagged-pins` on ci-actions v4.1.0** (was v1.8.0), in `check`'s `pins` job and in `self-check`. v1.8.0 fetched its binary straight from github.com, with no retry and without the runner's GitHub-release mirror (`CI_RUNNER_GITHUB_RELEASES`, ci-actions v3.13.0 and later). On kernel's fg runners that download failed now and then (`curl: (22) ... error: 618`), and v1.8.0 then reported it as "names no release archive", although the pin is a release. The only `tagged-pins` change since v1.8.0: v1.16.0 no longer lists truvity/ci-cache by default. **Upgrade:** none.

## v7.1.0

- **ci-actions v4.1.0 everywhere** (was v3.14.2; `tagged-pins` stays at v1.8.0). Between the two, v4.0.0 removed `openbao-secrets`, which no workflow here calls, and v3.15.0 added `ssm-secrets`; nothing else a workflow here uses changes, except:
- **`auto-release` cuts the version a person declares.** When the CHANGELOG's first `## ` heading names a version newer than the newest tag, `tag` cuts exactly that version with no heading PR; before, it cut `latest + 1 patch` and opened a heading PR for it above the declared heading, so a minor or major had to be tagged by hand. A merge titled `chore: release vX.Y.Z` is released at once by the gate, outside Monday's batch. `## Unreleased` on top, an older first heading, a pre-release and `changelog-heading: never` keep the old behaviour. **Upgrade:** none; to release a minor, merge a `chore: release vX.Y.0` PR that renames `## Unreleased` to `## vX.Y.0`.

## v7.0.0

- **Breaking: the goreleaser-pro licence and the SSM read that served it are removed from `release-private`, and the licence secret from `integration`.** Callers read their secrets through the `ssm-secrets` action in their own steps, and goreleaser OSS is used, so no licence is read. Removed from `release-private`: the inputs `install-goreleaser-pro`, `goreleaser-secret-role`, `goreleaser-secret-path`, `goreleaser-licence-path`, `ssm-issuer`, `ssm-account` and `ssm-region` (the last three only fed the licence read), the OpenBao inputs `openbao-issuer`, `openbao-address`, `openbao-namespace` and `openbao-ca`, the `goreleaser-key` secret, and the steps "Install goreleaser-pro" and "Read the goreleaser licence from SSM" (with `GORELEASER_KEY` in the release step's environment). Removed from `integration`: the `goreleaser-key` secret and `GORELEASER_KEY` in the lane build step. A caller that still passes a removed input or secret fails at workflow validation once it moves to this release; a caller pinned to an earlier release commit is unaffected. The workflow no longer references any `ci-actions/ssm-secrets` or `openbao-secrets` pin. docs/secrets.md now describes only the `ssm-secrets` action. **Upgrade:** drop the removed inputs and the `goreleaser-key` secret from the calling job, and install the free goreleaser through the repository's own toolchain (devbox); a repository that does not use a Pro-only feature needs nothing else.

## v6.6.0

- **`release-private` reads the goreleaser-pro licence from SSM, through ci-actions' `ssm-secrets` (v3.15.0).** New inputs: `ssm-account` and `ssm-region` (empty `ssm-account` skips the read and keeps the `goreleaser-key` secret), `goreleaser-secret-role` (default `ci-reader-goreleaser`), `goreleaser-secret-path` (default `/shared/internal/infra/ci/goreleaser`) and `ssm-issuer` (empty falls back to `openbao-issuer`). The read keeps its `continue-on-error` and the `goreleaser-key` secret behind it. The caller job still needs `id-token: write`, and the role and the issuer's grant must exist before a caller sets `ssm-account`; the licence arrives as `GORELEASER_KEY` as before. The `openbao-issuer`, `openbao-address`, `openbao-namespace`, `openbao-ca` and `goreleaser-licence-path` inputs are deprecated: still declared, no longer read (except `openbao-issuer` as the `ssm-issuer` fallback), and removed in a later release. **Upgrade:** a caller that passed the `openbao-*` inputs and `goreleaser-licence-path` swaps them for `ssm-issuer`, `ssm-account` and `ssm-region`; until it does, the licence comes from the `goreleaser-key` secret alone. docs/secrets.md describes both.

## v6.5.2

- **ci-actions v3.14.2 everywhere** (was v3.14.1; `tagged-pins` stays at v1.8.0). `publish-nix-flakes` in `release-public` hands `nix-store --add-fixed` absolute archive paths: v3.14.1 passed them relative to the checkout while running in the flake directory, and truvity/sluis v1.82.2 failed with `opening file ".../nix-flakes/dist/<archive>": No such file or directory`. **Upgrade:** none.

## v6.5.1

- **ci-actions v3.14.1 everywhere** (was v3.13.0; `tagged-pins` stays at v1.8.0). For `release-public`: `publish-nix-flakes` now builds each flake from the local archives (`nix-store --add-fixed`) instead of downloading them from the release, so a repository with immutable releases can keep its release a draft until every asset is on it (truvity/sluis v1.82.1 failed with `cannot download ... from any mirror`). The `ci-actions` binary is built with Go 1.26.11 (GO-2026-6859). Also from v3.14.0: `policy-conformance` C8 makes `Consumers` optional and accepts a `Platform part and company part` section; a README that passed before still passes. **Upgrade:** none.

## v6.5.0

- **The company caller templates follow v6.4.0.** `templates/company/config` and `templates/company/delivery` pin v6.4.0, and the `config` template passes `tenant-validate: true` (a `delivery` repository holds no bundle, and the job refuses the input there). The "not yet usable" paragraph is gone from both; each says what a green run still does not validate. `hack/templates-cases.sh` holds them to the truvity/ci-actions kits at the commit that carries those lines. The kits stay `enabled: false` until `TENANT_INPUTS` can be a moving tag with a verified signature.
- **ci-actions v3.13.0 everywhere** (was v3.10.0 in most workflows and v3.11.0 in the `company-*` jobs of `check`; `tagged-pins` stays at v1.8.0). Three changes reach every job that runs these actions, with no input to set. A `recipe` that runs a moon task now runs `moon setup` first, so moon's own proto install has finished before it starts tasks; before, a caller such as trust-form/wallet failed with `proto-shim: Failed to execute proto ... Permission denied (os error 13)`. GitHub release downloads (v3.13.0's #119) go through the runner's mirror when the runner sets `CI_RUNNER_GITHUB_RELEASES`; a runner that does not set it sees no difference. `setup-devbox` retries a 5xx from its downloads.

## v6.4.0

- **`tenant-validate` runs the real validator.** With `company-kind: config` and `tenant-validate: true`, `company-validate` builds truvity/policy's `tenant-validate` command at v1.57.0 (`go install` from the module, outside the checkout, checked by the Go checksum database; renovate moves the pin) and runs it on the `tenant/` bundle before the chart login. It loads and validates the bundle and prints the company and its pin; a refused bundle (exit 1) or a check that could not run (exit 2) fails the job, and so do a missing or linked `tenant/` and a `delivery` repository, which holds no bundle. It replaces the company's `tenant-validate` recipe, which the job no longer runs (setup-devbox now runs for `chart-gate` alone), so the templates' `Justfile` keeps only `chart-gate`. The input still defaults to false, still needs `tenant-inputs`, and no caller template passes it yet.
- **A green `company-validate` says what it did not validate.** Its last step prints, as a notice and a line of the step summary, each part of the gate that validated nothing: `tenant-validate` off, `chart-gate` off, the platform's registration check (the validator does not run it, and the fetched `tenant-inputs` are not read), `chart-gate` having run only the company's own recipe, and the content of a `delivery` repository's `pins/` and `values/`. docs/company.md lists them.
- **`hack/tenant-validate-cases.sh`, in `self-check`.** It builds the pinned validator as the job does, runs the step on acme and globex bundles (accepted, refused, and no, linked or wrong-kind `tenant/`), and removes the call to the validator and each rule of the step in turn, which must turn a case red; it also holds the coverage statements. `hack/company-cases.sh` gains the `delivery` refusal of `tenant-validate`.
- **Not in this release: the templates' pin.** The templates still pin v6.2.0. They move to the release that carries this entry, once it is tagged.

## v6.3.0

- **`check` takes `company-kind`, `tenant-inputs` and `chart-profile`: the gate of a company's own repository.** `company-kind` is `config` or `delivery`; empty, the default, adds nothing (the job names, `needs` and conditions of `runners`, `pins`, `policy-conformance` and `recipe` are unchanged, and `hack/company-cases.sh` holds that against v6.2.0's). Set, `company-boundary` runs beside `pins` (truvity/ci-actions `company-boundary`, offline: no Argo CD or Kargo object, Namespace, Secret with data or escaping symlink, and per kind more) and `company-validate` follows it: it fetches the digest-pinned `tenant-inputs` artifact read-only (anonymously, outside the workspace, never from the checkout; there is no input for a pull credential, so an artifact in a registry that needs one cannot be served), logs in to the chart registry with a read-only role through `chart-profile` (`chart-registry`, `access-roster-issuer`; the caller grants `id-token: write` for it), and runs the company's `tenant-validate` and `chart-gate` recipes when `tenant-validate` and `chart-gate` are true. Both of those inputs default to false, and `tenant-validate` is a stub until the policy repository releases its tenant validator: with it off nothing runs. Both jobs fail, and do not skip, for a pull request from a fork, for `pull_request_target` and for any other `company-kind`; a requested recipe without `tenant-inputs` or `chart-profile` fails too. `forbidden-import-prefixes` (or the organisation variable `COMPANY_FORBIDDEN_IMPORT_PREFIXES`) names the module paths no company repository, of either kind, may import, require or vendor. The new steps use ci-actions v3.11.0; every other step stays on v3.10.0.
- **`recipes` is optional, for a company repository.** A company repository may name no recipe; empty, the default, skips the `recipe` job, and every caller that passes `recipes` sees the job it saw before. A call with neither `recipes` nor `company-kind` fails in `pins` (`no-recipes`), as it failed validation before: it never goes green having run nothing.
- **`templates/company/config` and `templates/company/delivery`: the caller of a company's own repository, and `docs/company.md`.** Each is the `check.yaml` caller of one kind (`pull_request` only, `company-kind`, the `TENANT_INPUTS` and `CHART_PROFILE` repository variables, a strict fan-in `check`) with a `Justfile` whose `tenant-validate` and `chart-gate` recipes are stubs that fail until the validators they call are released. `hack/templates-cases.sh` holds each caller to truvity/ci-actions' caller-parity kit, refuses `pull_request_target`, a lenient fan-in and an empty sweep, and `actionlint` now also judges the templates. The templates pin v6.2.0, which predates the company inputs, as the kits do: move the pin to the first release that names `company-kind`.

## v6.2.0

- **`renovate-fleet` and `parity-fleet` take `runner-sizes`: the caller owns its fleet's size.** The same JSON object from name to size as `check`'s and `integration`'s, keyed by the one job each sizes: `'{"renovate":"MEDIUM"}'`, `'{"align":"LARGE"}'`. On the preview tier it is read before `runner-sizes.yaml` (the caller's `<owner>/*` row, then `*`, then MEDIUM). A value that is not one of the six sizes is never looked up, and the run fails once, in `discover`, before any repository's job starts; an absent or null entry means "not named". The default, `'{}'`, changes nothing: a caller that passes nothing keeps the size the table gives it today. `hack/runner-sizes.sh check` now guards both fleets as it guards `check` and `integration`, and also refuses a missing `Runner size is a size` step (NO STEP) and one that checks another entry than `runs-on` reads (NOT CALLER); `hack/runner-sizes-cases.sh` proves each refusal in all four workflows.

## v6.1.0

- **ci-actions v3.10.0 everywhere** (was v3.9.0; `tagged-pins` stays at v1.8.0). Two `setup-devbox` changes reach every job that runs it, with no input to set. A runner that exports `CI_RUNNER_GRADLE_BUILD_CACHE_TOKEN` has its Gradle builds send it as build cache credentials, only to the runner's own https build cache (`CI_RUNNER_GRADLE_BUILD_CACHE`, never a caller's `gradle-build-cache`); it is masked before anything is printed. A repository with `.moon` whose bazel-remote address is `grpcs://` gets moon's remote cache mTLS (`MOON_REMOTE_MTLS_*`) from the runner's BuildKit client certificate; any other case logs `moon remote mTLS: off (<reason>)` and changes nothing. A runner with neither sees no difference.

## v6.0.0

- **Breaking: `runner-sizes.yaml` names no repository.** Its rows for named repositories, deprecated in v5.13.0, are gone, and so are the per-repository lookups in the `runs-on` of `check`, `integration`, `renovate-fleet` and `parity-fleet`. A job that its caller's `runner-sizes` does not name gets the `*` row (the fleets: the caller's `<owner>/*` row, then `*`), else MEDIUM. Adoption: before you bump, put every size your repository had from a named row (other than MEDIUM, which is the default) into the `runner-sizes` input of your `check.yaml` and `integration.yaml` calls. `hack/runner-sizes.sh check` now refuses any row that names one repository, and still refuses an `<owner>/*` row whose owner is not in its `ORGS`; `hack/runner-sizes-named.txt` and `just runner-sizes-audit` are removed.

## v5.13.0

- **`check` and `integration` take `runner-sizes`: the caller owns its sizes.** A JSON object from recipe (or lane) to size, e.g. `'{"build":"XLARGE","lint":"LARGE"}'`, read on the preview tier before `runner-sizes.yaml`. A value that is not one of the six sizes is never looked up (`runs-on` falls through to the table, then MEDIUM), and the job fails on every tier with an error naming the recipe or lane; an absent or null entry means "not named". The default, `'{}'`, changes nothing: a caller that passes nothing keeps the size the table gives it today.
- **`runner-sizes.yaml`'s rows for named repositories are deprecated** and leave in the next major release; only `*` rows (and the fleets' `<owner>/*` rows) stay. Copy your rows into your caller's `runner-sizes` before that bump. The remaining rows are frozen by key in `hack/runner-sizes-named.txt`: `hack/runner-sizes.sh check` refuses a named row not listed there (a swap included), a listed row that is gone, a job that stops reading the input first, and a copy of the size list that differs; `hack/runner-sizes-cases.sh` (in CI) proves those refusals.

## v5.12.0

- **`release-public` pushes charts with helmctl 0.12.0 (was 0.8.0) and source maps with smctl 0.12.0 (was 0.7.1).** Two behaviours come with it, neither needing an input change. Since ocictl 0.11.0, `chart push` and `sourcemaps push` refuse to overwrite a tag that holds different content (exit 1, both digests named); the same content is a no-op. Since 0.12.0 every layer is compressed with a pinned compressor, so a chart's layer digests change once: a chart published by an older helmctl and pushed again at the same version is refused. A release pushes the tag's own new version, so none does; a rerun of a release run uses the workflow pin of that run, so it keeps the old helmctl. Publish a new version, or check the content and leave the tag, if one is refused. `--allow-overwrite` is not wired in. `helmctl` and `smctl` are deprecated aliases of `ocictl chart` and `ocictl sourcemaps`, still published for two more ocictl releases; a later change moves this workflow and ci-actions' `publish-charts` to the `ocictl` binary.

## v5.11.0

- **renovate-fleet drops the key-held private-module token path:** the `go-modules-client-id` input and the `GO_MODULES_APP_PRIVATE_KEY` secret are removed. Private Go modules are read with the `go-modules-github-app` token exchange (`access-roster`) only. No caller passed either, so this is a minor release.

## v5.10.0

- ci-actions v3.9.0 everywhere (was v3.7.0): `setup-devbox`'s `module-app` exchange.
- **`check` and `integration` take `module-app`, `module-app-repositories` and `access-roster-issuer`** and hand them to `setup-devbox`: the job reads private repositories with a short-lived, read-only token of a roster catalogue App, exchanged with its own identity token, instead of an App key passed as `module-app-private-key`. The caller grants `id-token: write`. The key inputs keep working for callers not yet moved.
- Docs: descriptions no longer name ARC; behaviour unchanged.

## v5.9.0

- **ci-actions v3.7.0**: every workflow pins it. `setup-remote-builders` waits for a waking builder (`wake-timeout`), which the `builder-wake-timeout` input below passes on.
- **truvity/gitops `ci-verify`, `lint`, `ci-verify-guard`, `ci-verify-pins` and `vuln` run on XLARGE** (owner Q8 a), were LARGE. A cold compile of the big Pulumi SDKs needs more than 12 GiB: truvity/gitops#4178 was OOM-killed three times compiling pulumi-cloudflare after an x/net bump invalidated its cached build. XL is 8 vCPU / 20 GiB since the five devel shapes. gitops pins the new tag in its `ci.yaml` and `security.yaml`.
- **Jobs right-sized to the five devel shapes** (owner D109; measured peaks over five days of `grun.job.peak`). The table's sizes are now S 1 vCPU / 8 GiB (was 1/4) and XL 8 / 20 (was 8/16) on the preview tier; deploy truvity/gitops's `feat(grun): five devel runner shapes` first, or a SMALL job runs on the old 1/4 GiB.
- **LARGE to MEDIUM:** eudi `build`/`test`/`lint`, dms `test` (5.9 GiB at most, the tightest row: watch it), docs `build`, keycloak `charts`/`library`, and trust-form's cra-ext-front, internal-dashboard-backend/-frontend, openapi-contracts, public-api, schemas-library, tf-bughunter, tf-config and wallet-mobile rows. gitops, the dms and eudi suites stay LARGE; wallet `ci` stays XLARGE (12.9 GiB at most, now 8/20).
- **renovate-fleet runs on SMALL** (4.65 GiB at most on 1 vCPU), was MEDIUM. The `trust-form/*` `MEDIUM_SPOT` row is gone: no row uses `MEDIUM_SPOT` any more, though the name stays valid until gitops drops the shape.
- **parity-fleet `align` runs on MEDIUM**, was SMALL: one vCPU throttled it 35% of the time.
- **`release-private`, `check` and `integration` wait for a waking builder.** Builders may be stopped while idle and started on demand by a TCP wake proxy that holds the first connection while they boot (35-60 s), longer than buildx waits (about 40 s; `--timeout` does not change it). The buildx step no longer bootstraps; the step after it runs `docker buildx inspect --bootstrap ci` every 10 s until the new input `builder-wake-timeout` (on each of the three workflows) (seconds, default 240; 0 is a single attempt) runs out, logs each attempt and the total wait, and fails naming the builder. A builder that is up answers the first try, with no sleep. The platform check now reads the same inspect output.

## v5.8.1

- **truvity/gitops `vuln` runs on LARGE again** (a `runner-sizes.yaml` row over the `*` MEDIUM row). Its measured peak is 5.8 GiB, 95% of MEDIUM with the 30% headroom, and the caller records 12.5-13 GiB while the Go toolchain had reachable advisories. Every other `vuln` stays MEDIUM.

## v5.8.0

- **`renovate-fleet` and `parity-fleet` also read an owner's row.** In `runner-sizes.yaml` a fleet job's size is the target repository's row, else its owner's `<owner>/*` row (the caller's `github.repository_owner`), else the `*` row, else MEDIUM. `hack/runner-sizes.sh check` refuses an `<owner>/*` row in a job whose `runs-on` does not look one up.
- **A sixth size, `MEDIUM_SPOT`: the MEDIUM shape on Fargate Spot**, label from `CI_RUNNER_LABEL_MEDIUM_SPOT`. It is a trial. A Spot task can be stopped with two minutes' warning, so it is only for work a rerun absorbs, and never for the stable tier. An organisation without the variable keeps the caller's runner.
- **trust-form's renovate fleet runs on `MEDIUM_SPOT`** (`trust-form/*` row; peak 3.9 GiB). Every other fleet job is unchanged.

## v5.7.0

- **One table decides each job's runner size: `runner-sizes.yaml`.** On the preview tier (the caller's `runner` is one of its organisation's `CI_RUNNER_LABEL_<SIZE>` labels) `check` (recipes and `pins`), `integration` (lanes), `renovate-fleet` and `parity-fleet` resolve each job's size from the table: the row for the repository and the recipe, lane or job, else the `*` row, else MEDIUM. The label is the organisation variable `CI_RUNNER_LABEL_<SIZE>` for one of XSMALL, SMALL, MEDIUM, LARGE and XLARGE. Callers pass no sizes; a job moves by a row and a release. Job names and required checks do not change.
- **Off the preview tier nothing changes.** A hosted label (every public repository), `CI_RUNNER_LABEL_STABLE` and any other label are used as given, and a size whose variable the organisation does not have (XSMALL and XLARGE until they are set) falls back to the old resolution. `small-recipes`, `small-runner`, `medium-recipes` and `medium-runner` are deprecated: still accepted, read only in that fallback. Remove them when you bump.
- **The first table (2026-10-24).** `pins` runs on XSMALL everywhere; renovate-fleet jobs on MEDIUM and parity-fleet jobs on SMALL (both were LARGE); `vuln` on MEDIUM everywhere; truvity/dms `test-sdk-java` and truvity/docs `lint`/`test` on MEDIUM; trust-form/wallet `ci` and trust-form/trustform-front `build` on XLARGE, because their peak memory x 1.3 is over LARGE's 12 GiB or the old medium. Every other job on LARGE before stays on LARGE by its own row, the integration suites included; every other job gets MEDIUM, which is where it was.
- **`hack/runner-sizes.sh`, in CI.** `check` refuses a size that is not one of the five, a `<workflow>/<job>` that is not a job resolving from the table, a repository outside the estate's organisations, and a rendered copy that differs from the table; `render` (`just runner-sizes`) writes the copies; `audit` (`just runner-sizes-audit`) looks each named recipe and lane up in its caller with a maintainer's `gh` session.

## v5.6.4

- **ci-actions v3.6.4: the release gate also ignores Dependabot's own update jobs.** `require-green-checks` (in `release-private.yaml`) refused a tag when the check run `Dependabot` (job of the `Dependabot Updates` workflow, app `github-actions`) was red, which it is without a Dependabot token; it refused truvity/docs `v0.42.5`. The gate now drops a check run from `github-actions` or `dependabot` named `Dependabot` or `Dependabot Updates`; the same name from another app still counts. Every ci-actions pin moves from v3.6.3 to v3.6.4; nothing else changes for callers.

## v5.6.3

- **`renovate-fleet` installs `uv` and `poetry` when the runner has none.** Renovate regenerates `uv.lock` with `uv lock` and `poetry.lock` with `poetry update --lock`; with neither tool on PATH the pull request carried an artifact error (`spawn uv ENOENT`, `spawn poetry ENOENT`), so lock-file-only security fixes never landed (truvity/url-shortener's `uv.lock` files, trust-form/phoenix's `tools/tfmigrate/poetry.lock`). Two new steps, in the style of the devbox one: `uv` is the checksum-verified static release binary from astral-sh/uv (0.13.5), `poetry` (2.5.1) is installed with `uv tool install`. Both go to `$RUNNER_TEMP/bin`, which is on PATH for the renovate step, and each step is skipped when the tool is already on PATH. Both versions carry a `# renovate:` comment so Renovate keeps them current. Nothing changes for callers; a runner needs outbound access to github.com (the uv release) and PyPI (poetry, plus a Python download when it has none that poetry supports).

## v5.6.2

- **ci-actions v3.6.3: the release gate ignores GitHub's dependency-graph jobs.** `require-green-checks` (in `release-private.yaml`) refused a tag when the Dependabot graph-submission check run `update-<ecosystem>-graph` (`update-go_modules-graph`, ...) was red, which it is with "Dependabot job token is not set" on any push that touches a manifest; it killed truvity/eudi's `eudi/v1.9.1`. The gate now drops that job (app `github-actions` or `dependabot`, name `update-*-graph`). Every ci-actions pin moves from v3.6.2 to v3.6.3; nothing else changes for callers.

## v5.6.1

- **ci-actions v3.6.2: the private release gate waits for the tagged commit's checks.** `release-private.yaml`'s `require-green-checks` used to fail at once when a tag was pushed right after its commit, because the commit's own `check` was still running; the release then never published and a re-run was refused once master moved on. It now polls the tagged commit's checks for up to 20 minutes, fails at once on a failure, and fails with a clear message on timeout. Every ci-actions pin moves from v3.6.1 to v3.6.2; nothing else changes for callers, but give release jobs about 20 minutes of extra headroom.

## v5.6.0

- **`canary.yaml` is removed.** The reusable workflow that checked the CI plane from the runner a job lands on (org variables, caches, proxies, registries, AWS identity, remote builders) had one caller, truvity/dms's `canary.yaml`, deleted in truvity/dms#254, and none remain in truvity, trust-form or finttech. A caller still pinned to an earlier tag keeps working at that tag; one that moves to v5.6.0 or later must delete its `uses: truvity/ci-workflows/.github/workflows/canary.yaml` job first. The README row and the mentions in `docs/estate-lifecycle.md` go with it. No other workflow changes.

## v5.5.0

- **A runner's own BuildKit cache (`CI_RUNNER_BUILDX_CACHE`) wins over the `buildx-cache` input.** The preview and the stable tier of an organisation each have a registry cache in their own account, and one organisation variable cannot name both. A runner that exports `CI_RUNNER_BUILDX_CACHE` (the Fargate runners of both tiers do, `runnerEnvironment.buildxCache` in truvity/grun) now decides which cache a job uses; with none exported nothing changes. Either value must be one `<registry>/<repository>` reference with no tag and no space, else the step fails before anything builds.
  - `release-private`, `integration`: a new step "Resolve the BuildKit cache" (before the release or build step) logs the source and hands the winner, as a step output, to `CI_BUILDX_CACHE` of that step (and to the warm-cache report in `integration`).
  - `check`: the step "ECR registry to log into" resolves it first, derives the registry to log into from the winner, and exports the winner as `CI_BUILDX_CACHE` to the later steps of the job (the job-level value is the caller's).
  - The Go build cache and the archive caches need no change here: `go-cache-bucket` and `go-cache-region` are passed to `setup-devbox` and `s3-cache` as before, and a runner that exports `CI_RUNNER_GOCACHE_S3_BUCKET` / `_REGION` wins over them inside truvity/ci-actions (`release-private` passes no cache input at all and now gets the cache from the runner). That needs the ci-actions release that carries it: the pin bump follows it in this repository. A kind-tier lane of `integration` still blanks the bucket it passes; a runner that exports its own bucket is not a kind lane's runner.

- **`truvity/ci-actions` pins move to v3.6.1** (every v3.3.1 pin, one commit): a runner's own cache bucket and BuildKit cache reach `setup-devbox`, `s3-cache` and `setup-remote-builders`.

## v5.4.0

- `check.yaml` takes two optional inputs for a build tool that keeps its own cache on the runner, such as `~/.gradle/caches`. `cache-paths` is the files and directories to keep, one per line (`~` works, no globs); `cache-key-files` is the globs, one per line, whose hash names the cache (empty, or globs that match nothing, use `**/gradle.lockfile`, `**/yarn.lock`, `**/package-lock.json`, `**/pnpm-lock.yaml`, `**/go.sum` and `devbox.lock`). With `cache-paths` set, every recipe job restores its cache after `setup-devbox` and before the recipe, and saves it afterwards, also when the recipe failed, when the exact key was missing. The key is the OS, the architecture, the recipe and the hash, so a changed lockfile starts a new cache that the newest earlier one of the same recipe warms. It goes through `truvity/ci-actions` `s3-cache` with the caller's `go-cache-bucket` and `go-cache-region` (the CI cache bucket, fail-open; GitHub's cache when the runner has no bucket credentials). A caller passes `cache-paths` only from a job that may use the CI plane's caches. Empty (the default) adds no step and changes nothing for existing callers.

## v5.3.0

- `auto-release`: a new optional `runner` input (default `ubuntu-latest`, so every existing caller is unchanged) sets the runner label of all its jobs (`preflight`, `tag`, `tag-roster`). Until now they were hard-coded to a GitHub-hosted runner, which a private repository on an estate runner could not avoid. The release step runs `gh`, so an estate runner must carry it.

## v5.2.3

- `canary`: the buildx bootstrap of each builder now passes the certificate name the way the build workflows do. With `CI_BUILDKIT_TLS_DIR` set, the runner's `CI_BUILDKIT_TLS_SERVERNAME` (checked as a plain DNS name, like in `check`, `integration` and `release-private`) is added as the `servername` driver option. Before, the canary verified the server certificate against the endpoint host, so on a runner whose builders are reached through a service name the certificate does not carry, every `CI_REMOTE_BUILDERS[n]` row failed with `context deadline exceeded` while real builds passed. A malformed name is a hard `CI_BUILDKIT_TLS_SERVERNAME` FAIL row; the report format is otherwise unchanged.

## v5.2.2

- Every `truvity/ci-actions` pin moves from v3.3.0 to v3.3.1 (`eae9926`), except `tagged-pins`. v3.3.0's `devbox-parity` took the repository from `GITHUB_REPOSITORY`, which in `parity-fleet` is the caller's own repository, so the label request failed with a 404 and no `chore/devbox-update` pull request was opened. v3.3.1 reads the checkout's `origin` remote first. Nothing else changes.

## v5.2.1

- `renovate-fleet`: installs the devbox release binary before Renovate runs when the runner has none on `PATH`. Renovate's `devbox` manager refreshes `devbox.lock` by running `devbox update <package> --no-install`; on a GitHub-hosted runner that was `spawn devbox ENOENT`, an artifact error on every devbox pin bump, and a red job. The binary (pinned to a release, kept current by the annotated-pin rule) is checked against the release's `checksums.txt`, needs no privilege and no nix, and is added to `PATH` for the Renovate step. A runner that bakes devbox is left alone.
- Every `truvity/ci-actions` pin moves from v3.2.0 to v3.3.0 (`e6f7599`), except `tagged-pins`. v3.3.0's `devbox-parity` opens the `chore/devbox-update` pull request through the GitHub API instead of the `gh` binary, so `parity-fleet` no longer fails with `exec: "gh": executable file not found in $PATH` on a runner without the GitHub CLI. Nothing else changes in this repository's workflows.

## v5.2.0

- **A BuildKit client certificate may be passed as PEM environment variables, not only as files in a directory.** A runner that gets the certificate as environment variables (a container task with secrets) exports `CI_BUILDKIT_TLS_CA_PEM`, `CI_BUILDKIT_TLS_CERT_PEM` and `CI_BUILDKIT_TLS_KEY_PEM`; a runner with a mounted Secret keeps exporting `CI_BUILDKIT_TLS_DIR` (and `CI_BUILDKIT_TLS_SERVERNAME`).
  - `check`, `integration`, `release-private`, `canary`: a new step runs `truvity/ci-actions/setup-buildkit-tls` right before the step that reads `CI_BUILDKIT_TLS_DIR` ("Plan the remote builders"; the check inside `canary`). With `CI_BUILDKIT_TLS_DIR` set it changes nothing. With it unset and all three PEM variables set, it checks each is PEM of the right type, writes `ca.pem`, `cert.pem` and `key.pem` to a fresh directory under `$RUNNER_TEMP` and exports it as `CI_BUILDKIT_TLS_DIR`, so the existing check and the mutual-TLS driver options work unchanged. With only some of the three it fails and names the missing ones. No value is printed and the key is masked; the log says only which source won. In `check`, `integration` and `release-private` the step carries the planning step's condition, so it runs only where builders are planned; in `canary` it always runs and does nothing when nothing is set.
  - Every `truvity/ci-actions` pin moves from v3.1.0 to v3.2.0 (`efb03ea`), except `tagged-pins`.

## v5.1.0

- **A runner's own environment overrides the cache addresses (`CI_RUNNER_*`).** `CI_RUNNER_GOPROXY`, `CI_RUNNER_NPM_REGISTRY`, `CI_RUNNER_BAZEL_REMOTE_CACHE` and `CI_RUNNER_REMOTE_BUILDERS`, exported in the runner's process environment (a pod spec, a task definition), win over the matching input and organisation variable. Precedence: runner environment, input, organisation variable, legacy default. Nothing changes while none of them is set, so the stable tier is untouched.
  - `check`, `integration`, `release-private`, `renovate-fleet`: the "Point npm and yarn at the CI-plane cache" step takes `CI_RUNNER_NPM_REGISTRY` first and logs the source; `renovate-fleet` does the same for its GOPROXY probe (`CI_RUNNER_GOPROXY`).
  - `check`, `integration`, `release-private`: the "Plan the remote builders" step takes `CI_RUNNER_REMOTE_BUILDERS` first and logs the source. Whether builders are used at all stays the caller's choice (a non-empty `remote-builders`).
  - `canary`: probes the effective values and prints a `<VAR> source` row per variable (runner, organisation variable or unset).
  - Every `truvity/ci-actions` pin moves from v3.0.1 to v3.1.0 (`b87532f`), whose `setup-devbox` applies the override to GOPROXY and bazel-remote (exporting the winner as `CI_BAZEL_REMOTE_CACHE`) and whose `setup-remote-builders` applies it to the builders. See docs/estate-lifecycle.md.

## v5.0.0

- **Breaking: every `truvity/ci-actions` pin moves from v2.1.1 to v3.0.1 (`70af68e`), except `tagged-pins`, and with it `policy-conformance` reports rule C18 as an error.** C18 says workflow and action YAML is runner-agnostic: no in-cluster service address, no expression on `runner.environment`, no static AWS credential. A caller of `check` that runs `policy-conformance` in strict mode and whose workflow files still hold one of these goes red. Adoption: fix the finding, or exempt it in `.github/policy-conformance.yaml` (`exempt: C18` with a `reason` and the `paths` it covers). This repository exempts the legacy in-cluster npm cache default in `check`, `integration`, `release-private` and `renovate-fleet`, until the org variable is set and the default is deleted. v3.0.0 also makes the actions decide by configured capability instead of `runner.environment` (`s3-cache` uses the bucket whenever `bucket` is set and the runner has credentials, else GitHub's cache; `setup-cache`'s `usable` follows the bucket alone), and v3.0.1 makes `setup-devbox` run that `setup-cache`. `setup-devbox` gains the `npm-registry` and `bazel-remote` inputs, which no workflow here sets yet. `tagged-pins` stays at v1.8.0.

- **Every address comes from an input or an org variable; the buildx builders are `docker/setup-buildx-action` with the remote driver.** While the new variables below are unset, a self-hosted (ARC) runner and a GitHub-hosted one behave as before.
  - `check`, `integration`, `release-private`, `renovate-fleet`: new optional input `npm-registry`, falling back to the caller's `vars.CI_NPM_REGISTRY`. The "Point npm and yarn at the CI-plane cache" step probes `<registry>/-/ping` (2 seconds) and overrides npm and yarn only when it answers; an `http://` registry host is added to `YARN_UNSAFE_HTTP_WHITELIST`. LEGACY: while both are empty the step still probes the previous in-cluster address, so nothing changes until the variable is set; that default is to be deleted afterwards. The value must be a plain `http(s)://host[:port][/path]` URL, otherwise the step warns and leaves npm alone.
  - `check`, `integration`: new optional input `bazel-remote-cache`, falling back to `vars.CI_BAZEL_REMOTE_CACHE`, exported to the recipes (`check`) and lanes (`integration`) as `CI_BAZEL_REMOTE_CACHE` (empty when unset). Nix substituters are not wired by any workflow here: they come from the runner image's nix configuration, and `GOPROXY` already comes from `goproxy` / `vars.CI_GOPROXY`.
  - `check`, `integration`, `release-private` (ARC): `truvity/ci-actions/setup-remote-builders` is replaced by `docker/setup-buildx-action` (v4.4.1, the pin `release-private` already carries for hosted runners) with `driver: remote`: the first `platforms=endpoint` entry of `remote-builders` is the builder `ci`, every further entry is appended (`ci1`, `ci2`, ...). When the runner provides `CI_BUILDKIT_TLS_DIR` (a directory with `ca.pem`, `cert.pem`, `key.pem`) each node gets the driver options `cacert`, `cert` and `key`, plus `servername` when the runner also provides `CI_BUILDKIT_TLS_SERVERNAME`; without it the nodes are plain TCP, as before. `BUILDX_BUILDER=ci` is still exported, and a node that does not offer its declared platform still fails the job. The `remote-builders` format, the `_STABLE` variants the `release-private` caller passes and the empty-value error are unchanged. A `tcp://` or `unix://` endpoint is required; an entry without `=` is now refused instead of being used as both platform and endpoint.
  - No workflow asks `runner.environment` any more; each condition tests the capability it needs. The npm step (all four workflows) runs wherever `node-cache` allows: a configured registry is probed on any runner, and while none is configured the legacy in-cluster address is probed without a warning when it is silent (hosted runners). `renovate-fleet` probes an `https://` first `CI_GOPROXY` entry as it already did an `http://` one. `release-private` chooses the remote builders when `remote-builders` is non-empty and the hosted buildx and QEMU when it is empty, and `reclaim-disk` runs only where passwordless sudo and the hosted image's directories exist. `check`'s "remote builders need a self-hosted runner" guard now fires when a listed recipe has no `remote-builders`. `integration` drops `go-cache-bucket` on the kind tier (always GitHub-hosted); `check` documents that its bucket is passed only with an ARC runner label.
  - `check`: the "peak memory" step no longer depends on `/sys/fs/cgroup/memory.peak`: where it is missing or unreadable (hosted runners, ECS Fargate) it logs that and ends green. Fargate could report a peak through the task metadata endpoint later; that is not wired.
- **New `canary.yaml`: does the CI plane still work, from the runner a job lands on.** A reusable workflow that checks the shared contract's org variables are present (an unset one is a warning while optional; `require` makes named ones a failure), that each configured cache, proxy, registry and builder answers (HTTP HEAD or TCP connect, short timeouts), that `aws sts get-caller-identity` resolves through the repository's own credential chain, and that `docker buildx` bootstraps each builder of `CI_REMOTE_BUILDERS` (over mTLS when the runner provides `CI_BUILDKIT_TLS_DIR` with `ca.pem`, `cert.pem` and `key.pem`, over plain TCP otherwise). It prints one table and fails only on hard failures; `strict: false` turns an unreachable plane into warnings, for a GitHub-hosted runner. New optional variables it reads: `CI_NPM_REGISTRY` and `CI_BAZEL_REMOTE_CACHE`. It refuses a public repository, since the table prints the estate's addresses. No existing workflow changes.

## v4.1.1

- Every `truvity/ci-actions` pin moves from v2.1.0 to v2.1.1 (`47005bc`), except `tagged-pins`. v2.1.0's `s3-cache` could not restore on a real runner (every restore was a miss, so v4.1.0's golangci-lint and yarn caches never hit on the bucket); v2.1.1 fixes it. Nothing else changes.

## v4.1.0

- **`check`, `integration`: Actions cache traffic of self-hosted runners moves from GitHub's cache to the CI cache bucket.** The golangci-lint cache (`check`, lint recipe) and the yarn fetch cache (`integration`) use truvity/ci-actions `s3-cache/restore` and `s3-cache/save`. On a self-hosted runner whose caller passes `go-cache-bucket` (and `go-cache-region`, plus the endpoint and path-style variables, exactly as for the Go build cache) the cache is read and written under the `gha-cache/` prefix of that bucket, which the runners reach through a gateway endpoint instead of through the NAT; GitHub-hosted runners, callers without the bucket inputs and runners without usable credentials keep using GitHub's cache through the pinned `actions/cache`. No new input. `setup-devbox` (proto toolchain cache) takes the same path through the new ci-actions pin.
- `check`: **the golangci-lint cache is no longer saved on every run.** The key is `devbox.lock` + `go.sum` without the commit (restore falls back to the newest cache under the same `devbox.lock`), and the save step runs only when that exact key is missing, as the comment on the step explains. From v3.26.3 every run saved a new cache of 25 MB to 1.9 GB per repository, which made it the largest writer of Actions cache in the organisation. Trade-off: until the next dependency or toolchain bump, the analysis of packages changed since the saving run is redone on every run.
- Every `truvity/ci-actions` pin moves to v2.1.0 (`1af3b3f`), except `tagged-pins` (stays at v1.8.0). Between the previous pins (v1.17.0 and v1.18.0) and v2.1.0 the actions changed as the ci-actions changelog lists for v1.18.0, v2.0.0 and v2.1.0: `s3-cache` is new, `setup-devbox` takes the proto cache through it and loses the retired `go-cache-server` input (no workflow here passes it any more).

## v4.0.0

- **Breaking: the retired `go-cache-server` input is removed from `check` and `integration`.** It has been ignored (with a warning from setup-devbox) since the Go build cache went straight to `go-cache-bucket`, and neither workflow forwards it to setup-devbox any more. A reusable workflow refuses an input it does not declare, so a caller that still passes it fails: remove it. No caller in the truvity, trust-form, finttech or opwerm organisations passes it, and no `CI_GOCACHE_SERVER` org variable is left. The rule its description carried (the caller passes every cache input; no fallback to an org variable inside the workflow) now sits on `go-cache-bucket`. `docs/estate-lifecycle.md` drops the retirement note.
- Docs: the "until v3.0.0" history is gone from `docs/devbox-update.md`, `docs/estate-lifecycle.md`, `docs/renovate.md` and the `parity-fleet.yaml` header; each now says what the fleet shape does, not what it replaced. `docs/component-contract.md`, the stub left behind when the component contract moved to truvity/policy (`docs/contracts/component.md`), is deleted: nothing in the truvity, trust-form or finttech organisations links to it except this repository's own README, which now links truvity/policy only.

## v3.33.0

- **Git LFS objects are fetched at checkout, ON by default.** New `workflow_call` input `lfs` (boolean, default true) on `check`, `integration`, `release-private`, `release-public` and `release-pkl`, passed to the `actions/checkout` of the caller's repository as `lfs: ${{ inputs.lfs }}`. A repository that ships images or other binaries through Git LFS (truvity/docs shipped pointer files) built from pointer files because no checkout fetched LFS. Requires `git-lfs` on the runner: the ARC image has it since ci-plane v6.7.0 (`git lfs install --system`), GitHub-hosted runners ship it. Set `lfs: false` for a repository whose LFS objects the job does not need. A repository without LFS content sees no change. Checkouts that need no LFS objects set `lfs: false` explicitly and take no input: `check` `pins` and `policy-conformance`, the `auto-release` tag jobs, the sparse checkouts of the enrolment list or policy file in `parity-fleet`, `pkl-fleet` and `renovate-fleet`, and the checkouts of an enrolled consumer repository in `parity-fleet` and `pkl-fleet`. See README, "Git LFS at checkout".

## v3.32.0

- `check`: **stable file times for Go's test cache, ON by default.** New `workflow_call` input `stable-mtimes` (boolean, default true) runs truvity/ci-actions `stable-mtimes` right after the repository checkout and before `setup-devbox` and every recipe, in the recipe jobs only (not in `release-*` or `integration`). Go's test cache keys a cached result on the size and modification time of every file the test opened (the content is not hashed) and refuses to cache files modified in the last couple of seconds; a fresh checkout stamps every file "now", so in CI every test that reads repository files missed the cache although its result sat in the shared cache. The action gives each tracked file an mtime derived from its blob id and every directory with tracked files the constant 2000-01-01Z, so unchanged content has the same mtime on every runner and branch. Expect the first run after adoption to be cold, later runs to show `(cached)` packages. Opt out with `stable-mtimes: false` for a repository whose CI relies on make-style timestamp ordering (a committed generated file may be judged newer than a changed source). All other ci-actions pins in `check.yaml` move to v1.18.0 (`f9130c6`), which only adds the new action; `tagged-pins` stays at v1.8.0 as before.
- Docs: the "Signed images" verify commands in README now match what the signatures carry. The signer identity is `sign-images.yaml` in truvity/ci-workflows, not the caller's repository, so `--certificate-identity-regexp` names that workflow, and `--certificate-github-workflow-repository` plus `gh attestation verify --signer-repo truvity/ci-workflows` tie the check to the calling repository. The old commands fail on current signatures.

## v3.31.0

- Signed images, opt-in. New reusable workflow `sign-images.yaml`: for each image digest it runs `cosign sign --yes <repo>@<digest>` (keyless, GitHub OIDC) and `actions/attest-build-provenance` with `push-to-registry`, and fails the run on any error. `release-public` gains an `images` output (JSON `[{repo, digest}]` from `dist/artifacts.json`, `[]` when nothing was published); an image without a valid digest is left out with a `::warning::`, and that step never fails the release. `sign-images` has `require-images` (boolean, default true): it fails with "the release published no signable image digests" when `images` is `[]` or an entry lacks a `sha256:` digest; set false for a release that may publish no image. It is a second job rather than an input of `release-public` because a reusable workflow cannot widen the caller's permissions: requesting `id-token: write` inside `release-public` would stop every caller that has not granted it. A caller opts in by adding a `sign` job with `needs: release`, `contents: read`, `packages: write`, `id-token: write`, `attestations: write`, and `with: images: ${{ needs.release.outputs.images }}`. Callers that add nothing see no change. The plan is to fold this into `release-public` behind a `sign-images` input, defaulting to true, in a later major once all callers are migrated. See README, "Signed images".

## v3.30.0

- Every `truvity/ci-actions` pin in the workflows moves to v1.17.0 (`5811f05`), except `tagged-pins`. The v1.17.0 `setup-devbox` and `recipe` only add the opt-in `devbox-config` input, which no workflow here sets, so their behaviour is unchanged. The other actions are bumped because their ci-actions changelog shows no behaviour change between the old pin and v1.17.0: `auto-release`, `caller-parity`, `devbox-parity`, `enrolment-list`, `fleet-discover`, `fleet-step`, `pkl-fleet` (v1.13.0's additions are new outputs), `public-runners`, `publish-charts`, `publish-nix-flakes`, `release-pkl`, `require-green-checks`, `setup-remote-builders`, `token-exchange`, `token-inputs`, and the ones already at v1.16.0 (`cluster`, `openbao-secrets`, `policy-conformance`). `tagged-pins` stays at v1.8.0: from v1.16.0 it no longer lists the archived ci-cache library by default, which changes what it checks.

## v3.29.0

- `check`: new optional `devbox-config` input (string, default empty): a workspace-relative directory holding its own `devbox.json` and `devbox.lock`, so the job runs in a second, smaller devbox environment and downloads that closure instead of the repository's full one. It is passed to both `setup-devbox` and every `recipe` as `devbox run -c <dir>`; devbox makes that directory the project root and `just` finds the Justfile by searching parent directories, so recipes still run from the repository root. A second environment that ships no proto also needs `proto: "false"`. Empty (the default) changes nothing. The `setup-devbox` and `recipe` pins move to truvity/ci-actions v1.17.0, which carries the input.

## v3.28.0

- `release-private`: new optional `sbom-generator` input (the caller passes `vars.CI_SBOM_GENERATOR_STABLE`), exported to the release command as `GEMAAL_SBOM_GENERATOR`. With a gemaal that reads it, the release's image builds attest their SBOM with `--attest type=sbom,generator=<image>`, so the scanner image (`docker/buildkit-syft-scanner`) comes from the stable ECR pull-through cache instead of unauthenticated from Docker Hub. Empty (the default) changes nothing. `integration` gets no such input: snapshot builds carry no SBOM.

## v3.27.0

- `check`: opt-in remote BuildKit builders for recipes that build container images (validation builds that ran cold on GitHub-hosted runners). New inputs `remote-builder-recipes` (JSON array, default `[]`), `remote-builders`, `buildx-cache` and `ecr-registries`; the caller passes `vars.CI_REMOTE_BUILDERS` and `vars.CI_BUILDX_CACHE`, as `integration.yaml` already does. A listed recipe registers the shared builder (`setup-remote-builders`, `BUILDX_BUILDER`), logs into the ECR registries, and gets `CI_BUILDX_CACHE` in its environment so its `docker build` can add `--cache-from/--cache-to type=registry`. A listed recipe on a GitHub-hosted runner fails loudly before anything is built. Callers that list nothing see no change. Security note: a shared buildkitd shares `RUN --mount=type=cache` mounts by id across organisations; secrets passed per build are not persisted. Acceptable under the shared-cache rule (the enforced boundary is registry push and the stable tier).

## v3.26.4

- `release-private`: on a self-hosted runner the job now points npm and yarn at the CI-plane cache (same 2-second probe and fail-open behaviour as `check`'s step), so a release's host `yarn install` no longer pulls its packages straight from the public registry. GitHub-hosted runners are untouched. No input change.

- `renovate-fleet`: on a self-hosted runner each job now points npm, yarn and Go at the CI-plane caches, with the same 2-second probe and fail-open behaviour as `check`'s "Point npm and yarn at the CI-plane cache" step (npm and yarn registry; `vars.CI_GOPROXY` as `GOPROXY` once its first entry answers). Before, every one of the fleet's jobs (about 490 a week) installed renovate and its ~415 packages straight from the public registry and fetched Go modules direct. GitHub-hosted runners are untouched. No input change.

## v3.26.3

- `check`: the `runners` guard is skipped when the caller is a private repository. Its rule can only refuse a public repository, so for a private caller it proved nothing while costing a GitHub-hosted job (billed at the 1-minute minimum) on every run. An event without a visibility in its payload still runs it. `pins`, `policy-conformance` and the recipe jobs accept the guard skipped and still never run after it failed. No input or output change.
- `check`: the golangci-lint cache is keyed on the commit (`golangci-<os>-<devbox.lock>-<go.sum>-<sha>`), restores the newest entry under the same `devbox.lock` (same `go.sum` first), and is saved on every run. Before, the key was `devbox.lock` + `go.sum` and it was saved only on a miss, so after the first run on a given `go.sum` it was never written again and every run re-analysed everything changed since. No input or output change.

## v3.26.2

- The `policy-conformance`, `cluster` and `openbao-secrets` pins move to ci-actions v1.16.0. C5 orders CHANGELOG headings by semver precedence (a release above its release candidates passes); `openbao-secrets` runs `sluisctl` for the token exchange (falling back to `accessctl` with a warning) in `release-private`. No input or output change in this repository's workflows.
- `check` and `self-check`: the `policy-conformance` pin moves from ci-actions v1.8.0 to v1.15.1. C5 now orders CHANGELOG headings by semver precedence, so a release above its own release candidates (`## v1.74.0` over `## v1.74.0-rc.4`) passes instead of failing. No input or output change.
- `just pins` and the README consumer table no longer list the archived truvity/ci-cache.
- Docs and workflow comments name `sluisctl`, the renamed access-roster CLI (`accessctl` is its deprecated name). No workflow behaviour changes.

## v3.26.1

- Fix: `parity-fleet`, `renovate-fleet`, `pkl-fleet` and `auto-release` failed their preflight with "Unrecognized named-value: 'secrets'" since v3.26.0. The `token-inputs` action pinned at v1.10.0 carried a `${{ secrets... }}` expression in an input description, which the runner evaluates. The pin moves to ci-actions v1.15.1, which rewords it. No other change.

## v3.26.0

- Every `truvity/ci-actions/setup-devbox` pin moves to v1.15.0, which calls the in-repo `setup-cache` action instead of `truvity/ci-cache/setup@v0.2.0`. No other workflow change; the cache wiring is the ci-cache v0.3.1 action, moved. After this, no workflow here reaches truvity/ci-cache.

- `pkl-fleet.yaml`: the discover job's "Resolve the target version" and "Find the consumers that need a bump" (about 80 lines of curl and jq) are the `truvity/ci-actions/pkl-fleet` action (`step: target|consumers`), the last shell blocks of the workflow. Same inputs, outputs (`version`, `repositories`, `count`), log lines, annotations and API calls; `hack/pkl-fleet-cases.sh` keeps only the setup-devbox wiring assertion, the cases are Go tests in ci-actions.

- `pkl-fleet.yaml`: the dependency-URI rewrite, the resolve-and-regenerate step and the pull-request step (about 235 lines of shell, curl and jq) are the `truvity/ci-actions/pkl-fleet` action (`step: rewrite|resolve|publish`), and the commit-author lookup is `truvity/ci-actions/fleet-step`. Same inputs and outputs (`changed`, `breaking`, `from`, `url`), same refusals, API calls and pull-request text; their cases moved from `hack/pkl-fleet-cases.sh` to Go tests in ci-actions, which keeps only the target-version and consumer-discovery cases.

- `parity-fleet.yaml` and `renovate-fleet.yaml`: the small shell steps (print the job's OIDC claims in both discover jobs, the commit-author lookup, the default branch and parity settings read, the renovate approval, the available-majors table; about 150 lines of curl and jq) are the `truvity/ci-actions/fleet-step` action, one `step` each. Same step names, ids, outputs (`git-email`, `base`, `module-dirs`, `mode`), log lines, annotations and summary.

- `release-pkl.yaml`: the five shell steps (declared version, tag and changelog checks, asset checks, publish, smoke test; about 190 lines) are the `truvity/ci-actions/release-pkl` action, one `step` each. Same inputs, same outputs (`version`), same refusal texts and behaviour; `hack/release-pkl-cases.sh` is removed, its cases are Go tests in ci-actions.

- `release-private.yaml`: the "Require green checks on the tagged commit" step (102 lines of curl and jq, with an embedded self-test) is the `truvity/ci-actions/require-green-checks` action. Same rule, same log lines and `::error::` text, same exit status; it reads the API itself, so neither `curl` nor `jq` is needed on the runner for it.

- `parity-fleet`, `renovate-fleet`, `pkl-fleet` and `auto-release`: the inline token-input check (four copies) is the `truvity/ci-actions/token-inputs` action, and the inline enrolment-list read (four copies, `yq` and `jq`) is `truvity/ci-actions/enrolment-list`, both pinned at ci-actions v1.10.0. Same messages, same order, same exit status, same `names` output. Only a plain dotted `list` path is read now (no `yq` expression syntax), and `yq` and `jq` are no longer needed on the runner for it.

- `release-public.yaml`: the "Package and push charts" step (a 109-line embedded Python resolver and helmctl loop) is the `truvity/ci-actions/publish-charts` action. Same `charts`, `chart-root`, `chart-registry`, `chart-app-version`, `chart-images` and `require-image-digests` inputs, same refusal messages, same helmctl calls; `python3` is no longer needed on the runner for it.

- `parity-fleet`, `renovate-fleet`, `pkl-fleet` and `auto-release`: the inline token-input check (four copies) is the `truvity/ci-actions/token-inputs` action, and the inline enrolment-list read (four copies, `yq` and `jq`) is `truvity/ci-actions/enrolment-list`, both pinned at ci-actions v1.10.0. Same messages, same order, same exit status, same `names` output. Only a plain dotted `list` path is read now (no `yq` expression syntax), and `yq` and `jq` are no longer needed on the runner for it.

- `release-public.yaml`: the "Publish Nix flakes" step (a 149-line Python generator and nix loop) is the `truvity/ci-actions/publish-nix-flakes` action. The generated `flake.nix` is byte-identical, as are the uploaded asset names and the deterministic packing; `python3` is no longer needed on the runner for it.

- `parity-fleet`, `renovate-fleet`, `pkl-fleet` and `auto-release`: the inline token-input check (four copies) is the `truvity/ci-actions/token-inputs` action, and the inline enrolment-list read (four copies, `yq` and `jq`) is `truvity/ci-actions/enrolment-list`, both pinned at ci-actions v1.10.0. Same messages, same order, same exit status, same `names` output. Only a plain dotted `list` path is read now (no `yq` expression syntax), and `yq` and `jq` are no longer needed on the runner for it.

- `auto-release.yaml`: the release gate and the next-patch-tag step (each in two jobs) are the `truvity/ci-actions/auto-release` action (`step: gate` and `step: tag`) instead of inline shell. Same inputs, same `skip` output, same behaviour; its cases moved from `hack/auto-release-cases.sh` (removed) to Go tests in ci-actions.

- `parity-fleet`, `renovate-fleet`, `pkl-fleet` and `auto-release`: the inline token-input check (four copies) is the `truvity/ci-actions/token-inputs` action, and the inline enrolment-list read (four copies, `yq` and `jq`) is `truvity/ci-actions/enrolment-list`, both pinned at ci-actions v1.10.0. Same messages, same order, same exit status, same `names` output. Only a plain dotted `list` path is read now (no `yq` expression syntax), and `yq` and `jq` are no longer needed on the runner for it.

## v3.25.0

- The token exchange in `auto-release.yaml`, `parity-fleet.yaml`, `pkl-fleet.yaml` and `renovate-fleet.yaml` is `truvity/ci-actions/token-exchange` (pinned at v1.9.0) instead of the `truvity/access-roster` root action, so no reusable workflow references access-roster as an action. Same inputs and outputs.
- `release-private.yaml`: the ARC builder registration step is the `truvity/ci-actions/setup-remote-builders` action (pinned at v1.8.0, as `integration.yaml` already does) instead of an inline copy of its shell. Same input (`remote-builders`), same builder name (`ci`), same `BUILDX_BUILDER` export; the only visible difference is the wording of the error for an empty `remote-builders`.

## v3.24.1

- `release-pkl.yaml`: the smoke test now retries with exponential backoff, sleeping 10, 15, 20, 30, 45, 60, 60, 60 seconds (approximately 5 minutes total) instead of a constant 10 seconds 5 times, to account for CDN propagation delays when release assets are just published.

## v3.24.0

- New `pkl-fleet.yaml`: moves every consumer of a Pkl contracts library to its newest release, from one caller, as a matrix job per repository. Discovery is the fleet's (an enrolment list and `fleet-discover`), narrowed to repositories whose `PklProject` files hold a dependency URI into `source` (default `truvity/pkl-contracts`) that is not already at the target, so a run with nothing to do starts no runner. Each job rewrites the `package://` and `projectpackage://` URIs in every `PklProject` and `PklProject.deps.json` (the full-version and major-only `@<major>` forms), refusing before it writes on a URI it cannot read, a tag and package version that disagree, or a downgrade; runs the repository's `resolve` recipe (else `pkl-command project resolve` per project) and its `generate` recipe inside its devbox; and opens or updates one pull request on `<branch-prefix><version>` (default `pkl-contracts-<version>`), labelled `dependencies`, force-pushing only when the content changed and closing an older version's pull request as superseded. Auto-merge (rebase) is armed only for a bump that is not breaking (a new major, a new minor while the major is 0, or a prerelease target are breaking and carry `major`) and only with `require-check`. Inputs: `version` (empty: the latest release, which must be published), `dry-run` (read-only tokens, opens nothing), `auto-merge`, `source`, `branch-prefix`, `pkl-command`, and the token inputs of `parity-fleet`. The App needs `contents: write` and `pull_requests: write` on the consumers, as `parity-fleet` does. `hack/pkl-fleet-cases.sh` runs the blocks against stubbed `curl`, `devbox`, `just` and Pkl and a local git remote, and runs in `self-check` and `just check`.
- `docs/pkl.md`: a repository that authors Pkl contracts is checked with `check.yaml` and its own recipes (regenerate and require a clean tree, validate, compare with the last release), with no workflow of its own; the page maps the three checks to recipes and shows the caller, and documents `pkl-fleet` and how a caller triggers it.

## v3.23.0

- `auto-release.yaml` takes an optional `version-bump-command` for a repository that declares its version in files. It is a shell command run in the caller's checkout, inside devbox (set up with the pinned `setup-devbox` only when the input is set), with `VERSION` (`X.Y.Z`) and `TAG` (`vX.Y.Z`) in its environment. It runs after the CHANGELOG heading is written and before the commit, so the heading pull request carries the bump and the tag names the merge commit that has both; a bump that changes nothing fails the run. A resumed open heading PR is not bumped again, and a heading that already exists (a person prepared that release) is tagged as it stands. With a bump set, a dependency-only patch also gets its heading pull request, and `changelog-heading: never` is refused. The header carries an example caller for a Pkl repository. An empty input (the default) is today's behaviour exactly; `hack/auto-release-cases.sh` covers the bump, the empty bump, the resume and the refusals.

## v3.22.0

- New `release-pkl.yaml`: releases a repository's Pkl packages as GitHub Release assets, on a tag. It reads the declared version with the caller's `version-command` (empty: the tag is the version) and refuses unless the tag is `v` plus it and the CHANGELOG has a `## vX.Y.Z` heading; runs the caller's `just` recipe (`package-recipe`, default `package`); checks that every file under `output-dir` (default `.out`) is named for `@<version>` and has a matching `.sha256`; creates the release with the CHANGELOG section as notes and uploads every asset under its exact name, `@` included; then resolves the packages from github.com with `pkl-command` (and imports the modules named by `smoke-import`) against a fresh cache. A re-run completes a release that is missing assets and refuses one that holds an asset the build does not produce or one with different bytes. The caller grants `contents: write`. `hack/release-pkl-cases.sh` runs the checks, the publish step and the smoke test as written, against a stubbed `gh` and Pkl, and runs in `self-check` and `just check`.

## v3.21.0

- Every `truvity/ci-actions` pin moves from v1.7.0 to v1.8.0, which moves each action's logic into the `ci-actions` Go binary behind thin composites. The inputs and outputs the workflows use are unchanged. What a caller's runner needs changes: the first step of every action job fetches the checksum-verified release binary, so the runner needs `curl`, `tar` and `sha256sum` (or Go). `setup-devbox` installs devbox, when the runner does not bake it, into `$RUNNER_TEMP/bin` (on `PATH`) rather than `/usr/local/bin`, verified against the release checksums; a step that ran `/usr/local/bin/devbox` by absolute path must use `devbox` from `PATH`. `fleet-discover` now warns when `filter` is not a valid expression, and `caller-parity` treats a `kits.yaml` that is not valid YAML as an error.

## v3.20.0

- `release-public.yaml` can push a web application's JavaScript source maps with `smctl` (truvity/ocictl, pinned) right after GoReleaser, in the same job: new inputs `sourcemaps-image` (the GoReleaser image whose maps to push; empty, the default, is off), `sourcemaps-dir` (default `dist-sourcemaps`) and `sourcemaps-app` (the `{app}` of the repository when the image is named differently from the application, e.g. image `web` for `url-shortener`; empty, the default, is the image's last path segment). The version and registry come from `dist/`, so maps exist only for a version whose image was published, from the same build, and a failed push fails the release. The artifact lands in `{registry}/{owner}/sourcemaps/{app}` tagged with the version. No new permission: the `packages: write` callers already grant covers the push. Callers that leave `sourcemaps-image` empty are unchanged.
- `release-public.yaml` packages charts with helmctl 0.8.0 (was 0.6.1). A chart whose `Chart.yaml` `dependencies:` are not all present in `charts/` (a `file://` library chart in the same repository, or an `oci://`/`https://` one) has them resolved with `helm dependency build` before packaging, honouring a committed `Chart.lock`. A chart that commits its dependency archives and `Chart.lock` packages exactly as before: no dependency step, no network, the same bytes. Under `require-image-digests: true` the dependencies' `images:` must carry digests too.

## v3.19.0

- `release-public.yaml`'s `charts` input accepts a **repository-root path** beside the plain names it always took. An entry containing a `/` (`charts/service-lib`) is a path from the repository root: `chart-root` does not apply to it, so a chart that lives somewhere other than `chart-root` is published by the same call, under the same tag, as the ones that do. It is packaged, pushed and named by the last element of its path. A plain entry behaves exactly as before. A path that is absolute, has an empty, `.` or `..` element, or whose name is not a lowercase chart name is refused before anything is built, and so are two entries with the same last element. `hack/chart-paths-cases.sh` runs the resolution as written in the workflow, and runs in `self-check`.
- Every `truvity/ci-actions` pin moves from v1.6.1 to v1.7.0. No action asks for privilege any more: no root, no `sudo`, so the reusable workflows run unchanged on a runner under the Pod Security `restricted` profile. The inputs the workflows pass are unchanged.
- `setup-devbox` starts with a `preflight` step that prints the uid, whether `no_new_privs` is set, what `/bin/sh` is, and whether `HOME`, `RUNNER_TEMP` and the work directory are writable, and fails early with one message naming what is missing.
- `policy-conformance` C1 accepts a declared mirror chart: a chart that republishes a third-party artifact unchanged declares `annotations: {truvity.io/mirror: "<owner>/<repo>@<version>"}` in `Chart.yaml`, and its `version` (and `appVersion`, when present) must then equal that `<version>` instead of `0.0.0`.
- `tagged-pins` and `public-runners` run the `ci-actions` binary (the checksum-verified release archive of the pinned tag, or one on `PATH`, or a Go build); inputs, log lines and exit status are unchanged, and the runner needs curl and tar or Go.
- **Behaviour change for callers on GitHub-hosted runners:** `setup-devbox` no longer relinks `/bin/sh` to bash, so on a hosted runner `/bin/sh` stays dash. A `run:` step outside `devbox run` that needs bash semantics (`[[ ]]`, arrays, `pipefail`) must set `shell: bash` or `defaults.run.shell: bash`, and a Justfile whose recipes need bash should `set shell := ["bash", "-euo", "pipefail", "-c"]`. Inside `devbox run`, `sh` is bash already, so devbox scripts and `just` recipes are unaffected.

## v3.18.1

- Every `truvity/ci-actions` pin moves from v1.5.0 to v1.6.1. Its `setup-devbox` tolerates `no_new_privs`, so the reusable workflows run on non-root (Pod Security `restricted`) runners.

## v3.18.0

- `auto-release.yaml` writes the CHANGELOG heading itself before it tags, so a patch it cuts never leaves shipped changes under `## Unreleased`. A first `## Unreleased` with entries becomes `## vX.Y.Z` (dated only where the newest heading is); a dependency-only patch gets `## vX.Y.Z` with "Dependency updates." only where the newest patch tag has its own heading, and otherwise relies on C5's automatic-patch case. The heading goes in by a pull request the job arms for auto-merge, and the tag names the merged commit. A PR titled `docs(changelog): heading for the vX.Y.0 release` makes the job stand aside; a heading already present is never rewritten. New inputs `changelog-heading` (`auto`, `always`, `never`), `changelog-path` and `changelog-wait-minutes`. **Before a caller moves to this version** its issuer grant for the tagging App must carry `pull_requests: write` (the job now asks for it, except under `changelog-heading: never`), and the repository's auto-merge setting must be on; a key-held App needs the same permission. A repository whose ruleset wants an approval on the heading PR will see the run wait and fail red until someone approves; set `changelog-heading: never` there.
- `hack/auto-release-cases.sh` runs the tagging step against a real git repository and a stubbed `gh`: heading rename, dated headings, dependency-only patches, opt-out, an open release PR, a PR that never merges and is resumed, and an existing heading.

## v3.17.0

- truvity/ci-actions pins move to v1.5.0: `policy-conformance` accepts paired C13 exemptions (a list of entries, each with its own `checks`, `paths` and a required `reason`, so one exemption cannot widen another) and matches quoted exemption items.

## v3.16.0

- truvity/ci-actions pins move to v1.4.0: `policy-conformance` enforces C10's check-recipe half (the Justfile's `check` must not reach `vuln`), checks C13 (no estate fact as a default, no ticket key in a tracked file) and follows the contract's text for C5 (an automatic patch needs no heading of its own). A caller that set `skip: C13` no longer needs to; one that sets `strict: true` now fails on a hit.

## v3.15.0

- `auto-release.yaml` releases at once on a push whose merged change is a hand-written conventional `fix:`, `fix(scope):` or `fix!:`, besides the `security` lane. Renovate PRs (a Bot login containing `renovate`, or the `dependencies` label) never take it, so `fix(deps)` bumps still batch; `feat`, `chore`, `docs`, reverts and the rest wait for the weekly batch. The PR title decides; a title without a conventional prefix defers to the PR's commits (rebase merges). The bump stays one patch, `fix!` included. `workflow_dispatch` and the schedule are unchanged.
- `hack/auto-release-cases.sh` tests the gate, and runs in `self-check`.

## v3.14.2

- `default.json` labels vulnerability PRs `security` and automerges them, so every repo gets auto-release's security lane without a local copy.

## v3.14.1

- truvity/ci-actions pins move to v1.3.0: policy-conformance checker fixes (C1, C11, C12) and the `.github/policy-conformance.yaml` exemption file.

## v3.14.0

- `check.yaml` gains opt-in `policy-conformance` and `policy-conformance-strict` inputs that run truvity/ci-actions' `policy-conformance` action (v1.2.0) against the calling repository.
- Every `truvity/ci-actions` pin moves to v1.2.0, which pins ci-cache at a tagged release and inlines its own auto-release.
- Doctrine lives in truvity/policy: `docs/component-contract.md`, `golden-renders.md` and `estate-lifecycle.md` point at `docs/contracts/component.md` instead of restating it; the Go cache section says ci-cache's `setup` wires the caches.
- README documents all seven reusable workflows with their consumers; private repository names, ticket keys and a real App id are gone from public text; the fleet workflows use the access-roster action at v1.39.1; `renovate.json` extends this repository's own preset.

## v3.13.1

2026-09-29.

- Renovate preset: the "0.x minors are breaking" rule matches Go's
  `v`-prefixed versions, and gomod updates run `go mod tidy`.

## v3.13.0

2026-09-26.

- `integration.yaml` has two tiers, picked from the calling repository's
  visibility: a disposable kind cluster on a hosted runner for a public
  repository (through ci-actions' `cluster`), the shared development
  cluster for a private one. A public caller asking for `tier: shared` is
  refused.
- Licensed MIT.

## v3.12.2

2026-09-24.

- `release-public.yaml`: helmctl 0.6.1, which gives a chart only its own
  images.

## v3.12.1

2026-09-24.

- `release-public.yaml`: `KO_DOCKER_REPO` follows `image-repo`, and
  `IMAGE_TAG` drops the `v`.

## v3.12.0

2026-09-24.

- `release-public.yaml`: packages charts from the images GoReleaser just
  pushed.

## v3.11.0

2026-09-24.

- `release-public.yaml`: a chart can be packaged from a release manifest,
  digest-pinned.
- Docs: a caller-parity kit can be a block inside a file.

## v3.10.0

2026-09-24.

- `release-public.yaml`: a chart need not live at the repository's root.

## v3.9.0

2026-09-24.

- The composite actions moved to
  [truvity/ci-actions](https://github.com/truvity/ci-actions), with their
  history and case harnesses; the workflows here pin them there.

## v3.8.0

2026-09-24.

- `setup-devbox` delegates the cache wiring to `truvity/ci-cache/setup`.

## v3.7.1

2026-09-23.

- Workflows pin `setup-devbox` at v3.7.0.

## v3.7.0

2026-09-23. The action only.

- `setup-devbox`: the Go cache agent sizes its own local budget.

## v3.6.1

2026-09-23.

- Workflows pin `setup-devbox` at v3.6.0.

## v3.6.0

2026-09-23. The action only.

- `setup-devbox`: the agent's local budget is capped and it reports
  metrics; the caller, not the workflow, passes `go-cache-server`.

## v3.5.1

2026-09-23.

- Workflows pin `setup-devbox` at v3.5.0.

## v3.5.0

2026-09-23.

- `setup-devbox`: a `go-cache-server` input and the agent that uses it
  (since retired: the input is ignored and warns).

## v3.4.0

2026-09-23.

- Every shared workflow refuses a self-hosted runner in a public
  repository.

## v3.3.0

2026-09-23.

- `public-runners` action: refuses a self-hosted runner in a public
  repository.
- `check.yaml` refuses a caller that pins an untagged ci-workflows
  commit.

## v3.2.0

2026-09-22.

- `tagged-pins` action: a ci-workflows pin must name a release.

## v3.1.2

2026-09-21.

- Docs: `auto-release`'s `token-source` default is documented as a
  default, not a recommendation.

## v3.1.1

2026-09-21.

- `caller-parity` cases cover the shapes a private estate's callers
  have.

## v3.1.0

2026-09-21.

- `caller-parity`: the shared caller workflows are compared against
  canonical kits, and reported.

## v3.0.2

2026-09-21.

- Every internal action pin is one release commit.

## v3.0.1

2026-09-21.

- Action pins bumped (renovate's proposal, minus the deleted files).

## v3.0.0

2026-09-21. **Breaking.**

- The per-repository `renovate.yaml`, `devbox-update.yaml` and
  `auto-approve.yaml` are gone; `renovate-fleet.yaml` and
  `parity-fleet.yaml` run them once per estate.

## v2.x and earlier

2026-08-16 to 2026-09-21: v1.0.0 to v2.29.0, 54 tags. GitHub releases,
with notes, exist for v1.0.0 to v2.6.0; after that, the tag messages and
`git log` are the record. In outline:

- v1.0.0: the five shared workflows. v1.1.0: a named step per recipe.
- v2.0.0: **one job per recipe** in `check.yaml` (breaking: status
  contexts became `<caller job> / <recipe>`). v2.1.x: per-recipe peak
  memory reporting. v2.2.0: the small-runner tier. v2.3.x and v2.4.0:
  private Go modules through a GitHub App token.
- Later v2.x: the medium-runner tier; opt-in npm cache wiring; the shared
  `auto-release.yaml` with its security lane, then tokens from
  access-roster instead of an App key; deterministic chart publishing
  through helmctl; the shared renovate preset (`default.json`); the
  reusable `integration.yaml`; `release-private.yaml` on the CI plane's
  warm builders; secrets read from OpenBao at run time; and
  `renovate-fleet.yaml` / `parity-fleet.yaml`, one job per estate.
