#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
sha256sum -c .github/SHA256SUMS
mapfile -t files < <(cut -c67- .github/SHA256SUMS)
test "${#files[@]}" -eq 13
diff -u <(printf '%s\n' "${files[@]}" | sort) <(git ls-files -- . ':!.github/**' | sort)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
archive=terraform-aws-ksa-cloud-controls-v0.1.0-rc.1.zip
git archive --format=zip -o "$work/$archive" HEAD -- "${files[@]}"
unzip -q "$work/$archive" -d "$work/module"
manifest="$PWD/.github/SHA256SUMS"
(
  cd "$work/module"
  sha256sum -c "$manifest"
  terraform fmt -check -recursive
  for dir in modules/org-logging examples/complete examples/root; do
    terraform -chdir="$dir" init -backend=false -input=false
    if [[ "$dir" == examples/* ]]; then
      terraform -chdir="$dir" validate
      count=2
    else
      count=11
    fi
    terraform -chdir="$dir" test -no-color | tee "$work/test.log"
    grep -Fx "Success! $count passed, 0 failed." "$work/test.log"
  done
)
mkdir candidate
mv "$work/$archive" candidate/
(cd candidate && sha256sum "$archive" > "$archive.sha256")
