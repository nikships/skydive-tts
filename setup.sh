#!/bin/sh
# Installs MLX Audio and one voice model for TTS. Usage: sh setup.sh [voxtral|kokoro]
set -eu

voice="${1:-voxtral}"
case "$voice" in
    voxtral) model=mlx-community/Voxtral-4B-TTS-2603-mlx-6bit ;;
    kokoro) model=mlx-community/Kokoro-82M-bf16 ;;
    *) echo "Usage: sh setup.sh [voxtral|kokoro]" >&2; exit 2 ;;
esac

[ "$(uname -m)" = arm64 ] || {
    echo "TTS needs an Apple Silicon Mac." >&2
    exit 1
}

# Apps opened from Finder get a minimal PATH.
PATH="$HOME/.local/bin:$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

if ! command -v uv >/dev/null; then
    echo "==> Installing uv"
    installer=$(mktemp)
    curl -LsSf https://astral.sh/uv/install.sh -o "$installer"
    UV_NO_MODIFY_PATH=1 sh "$installer"
    rm -f "$installer"
fi

echo "==> Installing MLX Audio"
venv="$HOME/mlx-audio/.venv"
[ -x "$venv/bin/python" ] || uv venv --allow-existing --python 3.12 "$venv"
if [ "$voice" = kokoro ]; then
    # misaki[en] would also pull in PyTorch, which Kokoro does not need.
    uv pip install --python "$venv/bin/python" 'mlx-audio>=0.6.13' \
        misaki spacy num2words phonemizer-fork espeakng-loader \
        'en_core_web_sm @ https://github.com/explosion/spacy-models/releases/download/en_core_web_sm-3.8.0/en_core_web_sm-3.8.0-py3-none-any.whl'
else
    uv pip install --python "$venv/bin/python" 'mlx-audio>=0.6.13' 'mistral-common[audio]'
fi

echo "==> Downloading the voice model"
"$venv/bin/hf" download "$model"

echo "==> Done"
