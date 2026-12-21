#!/usr/bin/env bash
# Activates the project-local Rust toolchain inside ./.toolchain
# Usage: source scripts/env.sh

if [ -n "${ZSH_VERSION:-}" ]; then
    _WTW_SCRIPT_PATH="${(%):-%x}"
elif [ -n "${BASH_VERSION:-}" ]; then
    _WTW_SCRIPT_PATH="${BASH_SOURCE[0]}"
else
    _WTW_SCRIPT_PATH="$0"
fi

_WTW_ROOT="$(cd "$(dirname "$_WTW_SCRIPT_PATH")/.." && pwd)"
export WTW_ROOT="$_WTW_ROOT"
export RUSTUP_HOME="$_WTW_ROOT/.toolchain/rustup"
export CARGO_HOME="$_WTW_ROOT/.toolchain/cargo"
export PATH="$CARGO_HOME/bin:$PATH"

unset _WTW_SCRIPT_PATH _WTW_ROOT

echo "Activated What'sTheWord local toolchain:"
echo "  RUSTUP_HOME=$RUSTUP_HOME"
echo "  CARGO_HOME=$CARGO_HOME"
command -v rustc >/dev/null 2>&1 && echo "  rustc: $(rustc --version)"
command -v cargo >/dev/null 2>&1 && echo "  cargo: $(cargo --version)"
