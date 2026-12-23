# Uses the Rust toolchain kept inside Core/target when the system has none.
if ! command -v cargo >/dev/null 2>&1; then
    local_rust="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)/Core/target/toolchain/bin"
    if [ -x "$local_rust/cargo" ]; then
        export PATH="$local_rust:$PATH"
        export CARGO_HOME="${CARGO_HOME:-$local_rust/../../cargo-home}"
    elif [ -x "$HOME/.cargo/bin/cargo" ]; then
        export PATH="$HOME/.cargo/bin:$PATH"
    else
        echo "Rust bulunamadı. https://rustup.rs adresinden kur ve yeniden dene." >&2
        exit 1
    fi
fi
