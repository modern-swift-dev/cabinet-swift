#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output_directory="$repository_root/.build/documentation"
archive_directory="$output_directory/archives"
archive_path="$output_directory/Cabinet-Documentation.zip"
documentation_targets=(Cabinet CabinetZip)
expected_archives=()

mkdir -p "$output_directory"
rm -rf "$archive_directory"
rm -f "$archive_path"
mkdir -p "$archive_directory"

cd "$repository_root"
for target in "${documentation_targets[@]}"; do
    archive_name="$target.doccarchive"
    swift package --package-path "$repository_root" --allow-writing-to-directory "$archive_directory" \
        generate-documentation \
        --target "$target" \
        --output-path "$archive_directory/$archive_name"

    if [[ ! -d "$archive_directory/$archive_name" ]]; then
        echo "Expected documentation archive was not generated: $archive_name" >&2
        exit 1
    fi
    expected_archives+=("$archive_name")
done

(
    cd "$archive_directory"
    zip -qry "$archive_path" "${expected_archives[@]}"
)

unzip -tq "$archive_path" >/dev/null
echo "Created $archive_path"
