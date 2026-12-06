#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

readonly MINIMUM_PYTHON_VERSION="3.14"
readonly PANDOC_VERSION="3.9.0.2"
readonly VENV_DIR="$SCRIPT_DIR/.venv"
readonly PYTHON="$VENV_DIR/bin/python"
readonly PANDOC="$VENV_DIR/bin/pandoc"

python_cmd=""
python_candidates=(python3)
while IFS= read -r candidate; do
    [[ "$candidate" == "python3" ]] || python_candidates+=("$candidate")
done < <(compgen -c | grep -E '^python3\.[0-9]+$' | sort -Vr | uniq)

for candidate in "${python_candidates[@]}"; do
    if command -v "$candidate" >/dev/null 2>&1; then
        if "$candidate" -c 'import sys; minimum = tuple(map(int, sys.argv[1].split("."))); raise SystemExit(sys.version_info[:2] < minimum)' "$MINIMUM_PYTHON_VERSION" >/dev/null 2>&1; then
            python_cmd="$candidate"
            break
        fi
    fi
done

if [[ -z "$python_cmd" ]]; then
    echo "Python $MINIMUM_PYTHON_VERSION or newer is required (python3 or a versioned python3 executable on PATH)." >&2
    exit 1
fi

"$python_cmd" -m venv "$VENV_DIR"
"$PYTHON" -m pip install --upgrade pip
"$PYTHON" -m pip install -r "$SCRIPT_DIR/requirements.txt"
#"$PYTHON" -m nltk.downloader -d "$VENV_DIR/nltk_data" punkt_tab

installed_pandoc_version=""
if [[ -x "$PANDOC" ]]; then
    installed_pandoc_version="$("$PANDOC" --version 2>/dev/null | sed -n '1{s/^pandoc //;p;}')" || true
fi

if [[ "$installed_pandoc_version" != "$PANDOC_VERSION" ]]; then
    max_attempts=5
    downloaded=false

    for ((attempt = 1; attempt <= max_attempts; attempt++)); do
        echo "Installing Pandoc $PANDOC_VERSION (attempt $attempt of $max_attempts)..."
        if "$PYTHON" -c 'import pypandoc, sys; pypandoc.download_pandoc(version=sys.argv[1], targetfolder=sys.argv[2], delete_installer=True)' \
            "$PANDOC_VERSION" "$VENV_DIR/bin"; then
            downloaded=true
            break
        fi

        if (( attempt < max_attempts )); then
            delay_seconds=$((2 ** attempt))
            echo "Pandoc download failed; retrying in ${delay_seconds}s..." >&2
            sleep "$delay_seconds"
        fi
    done

    if [[ "$downloaded" != true ]]; then
        echo "Failed to install Pandoc $PANDOC_VERSION after $max_attempts attempts." >&2
        exit 1
    fi
fi

if [[ ! -x "$PANDOC" ]] || ! "$PANDOC" --version | sed -n '1p' | grep -Fxq "pandoc $PANDOC_VERSION"; then
    echo "Pandoc $PANDOC_VERSION is not available at $PANDOC." >&2
    exit 1
fi

export PLAYWRIGHT_BROWSERS_PATH=0
"$VENV_DIR/bin/rfbrowser" init --with-deps chromium

echo "Linux setup completed successfully."
