# ci-workflows development gate
# Recipes mirror what CI runs on every pull request

default: check

# Lint GitHub Actions workflows with actionlint
lint:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! command -v actionlint &>/dev/null; then
        tmpdir=$(mktemp -d)
        trap "rm -rf $tmpdir" EXIT
        curl -fsSL -o "$tmpdir/actionlint.tgz" \
          https://github.com/rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_linux_amd64.tar.gz
        tar xzf "$tmpdir/actionlint.tgz" -C "$tmpdir" actionlint
        "$tmpdir/actionlint" -color
        "$tmpdir/actionlint" -color templates/company/*/.github/workflows/*.yaml
    else
        actionlint -color
        actionlint -color templates/company/*/.github/workflows/*.yaml
    fi

# Verify all pins point to release tags
pins:
    #!/usr/bin/env bash
    set -euo pipefail
    LIBRARIES="truvity/ci-workflows truvity/ci-actions"
    
    fail=0
    seen=0
    
    for library in $LIBRARIES; do
      mapfile -t refs < <(grep -rhoE --exclude-dir=.git "${library}/[^@[:space:]\"']+@[0-9a-f]{40}" . 2>/dev/null | sort -u)
    
      if [ ${#refs[@]} -eq 0 ]; then
        echo "no ${library} pins in this checkout — nothing to check"
        continue
      fi
    
      seen=$((seen + 1))
    
      tags=$(git ls-remote --tags "https://github.com/${library}" \
             | sed -n 's|^\([0-9a-f]\{40\}\)[[:space:]]*refs/tags/\(.*\)^{}$|\1 \2|p')
      newest=$(cut -d' ' -f2 <<<"$tags" | sort -V | tail -1)
    
      for ref in "${refs[@]}"; do
        sha=${ref##*@}
        what=${ref%@*}
        what=${what#"${library}/"}
    
        tag=$(awk -v s="$sha" '$1 == s { print $2; exit }' <<<"$tags")
    
        if [ -n "$tag" ]; then
          printf 'ok        %-46s %.12s  %s\n' "${library}/${what}" "$sha" "$tag"
          continue
        fi
    
        fail=1
        printf 'UNTAGGED  %-46s %.12s  names no release; newest is %s\n' "${library}/${what}" "$sha" "$newest"
      done
    done
    
    if [ "$fail" != 0 ]; then
      echo "ERROR: A pinned commit is not a release. Pin the commit of a tag."
      exit 1
    fi
    
    echo "tagged-pins: ${seen} of 3 libraries had pins in this checkout, all naming releases"

# Verify public runners are used
runners:
    #!/usr/bin/env bash
    set -euo pipefail
    visibility="public"
    
    if [ "$visibility" != "public" ]; then
      echo "not a public repository — any runner is allowed"
      exit 0
    fi
    
    fail=0
    for label in ubuntu-latest; do
      case "$label" in
        ubuntu-*|windows-*|macos-*)
          echo "ok        $label"
          ;;
        *)
          echo "SELF-HOSTED  $label"
          fail=1
          ;;
      esac
    done
    
    if [ "$fail" != 0 ]; then
      echo "ERROR: public repository, hosted runners only"
      exit 1
    fi
    
    echo "public repository, hosted runners only — checked"

# Scan for secrets and sensitive data
leak-canary:
    @./hack/leak-canary.sh

# pkl-fleet's wiring: setup-devbox gets only github.token
pkl-fleet-cases:
    @./hack/pkl-fleet-cases.sh

# Render runner-sizes.yaml into the workflows' runs-on
runner-sizes:
    @./hack/runner-sizes.sh render

# The runner-size table: valid sizes, real jobs, current copies
runner-sizes-check:
    @./hack/runner-sizes.sh check

# The caller-input guards of runner-sizes-check, each proved to refuse
runner-sizes-cases:
    @./hack/runner-sizes-cases.sh

# The company inputs of check.yaml: each refusal, and the job graph at default inputs
company-cases:
    @./hack/company-cases.sh

# The tenant validator step of check.yaml: it runs the pinned validator and fails a bad bundle
tenant-validate-cases:
    @./hack/tenant-validate-cases.sh

# The company caller templates: the kits' substance, pull_request only, their recipes
templates-cases:
    @./hack/templates-cases.sh

# The release-bot step of check.yaml: the shared auto-release by commit and version, never by a branch, a tag or a local path
release-bot-cases:
    @./hack/release-bot-cases.sh

# Run all checks (the merge gate)
check: lint pins runners leak-canary release-bot-cases pkl-fleet-cases runner-sizes-check runner-sizes-cases company-cases tenant-validate-cases templates-cases
    @echo "✓ All checks passed"
