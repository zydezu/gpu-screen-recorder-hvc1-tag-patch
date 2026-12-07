#!/bin/sh -e

script_dir=$(dirname "$0")
cd "$script_dir"

usage() {
    cat <<EOF
Usage: $0 [--help]

Uninstall GPU Screen Recorder.

The default prefix is ~/.local for a normal user and /usr when run as root,
matching install.sh.

Environment variables:
  PREFIX      Install prefix (default: ~/.local, or /usr when run as root)
  BUILD_DIR   Build directory used for the install (default: build-local for per-user, build for system)

Examples:
  ./uninstall.sh                       # remove a per-user install
  PREFIX=/usr sudo ./uninstall.sh      # remove a system-wide install
EOF
}

case "${1:-}" in
    "") ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 1 ;;
esac

uid=$(id -u)
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"

if [ "$uid" -eq 0 ]; then
    prefix="${PREFIX:-/usr}"
    mode=system
else
    prefix="${PREFIX:-$HOME/.local}"
    mode=user
fi

if [ "$mode" = user ]; then
    build_dir="${BUILD_DIR:-build-local}"
else
    build_dir="${BUILD_DIR:-build}"
fi

if [ "$mode" = user ]; then
    case "$prefix" in
        "$HOME"|"$HOME"/*) ;;
        *)
            echo "Uninstalling from $prefix requires root." >&2
            echo "Run: PREFIX=$prefix sudo $0" >&2
            exit 1
            ;;
    esac
fi

echo "Uninstalling GPU Screen Recorder from $prefix"

if [ -f "$build_dir/build.ninja" ]; then
    # Make sure the build directory belongs to the prefix we are uninstalling.
    # Meson's uninstall log records absolute paths, so using the wrong build
    # directory would delete the wrong files.
    build_prefix=$(meson configure "$build_dir" 2>/dev/null | awk '$1 == "prefix" { print $2; exit }')
    if [ -n "$build_prefix" ] && [ "$build_prefix" != "$prefix" ]; then
        echo "Build directory '$build_dir' was configured for prefix '$build_prefix', not '$prefix'." >&2
        echo "Use PREFIX=$build_prefix, or BUILD_DIR=<the build directory used for this install>." >&2
        exit 1
    fi
    ninja -C "$build_dir" uninstall
else
    echo "No build directory found at '$build_dir'; removing installed files directly."
    rm -f \
        "$prefix/bin/gpu-screen-recorder" \
        "$prefix/bin/gsr-cli" \
        "$prefix/bin/gsr-kms-server" \
        "$prefix/include/gsr/plugin.h" \
        "$prefix/lib/systemd/user/gpu-screen-recorder.service" \
        "$prefix/lib/modprobe.d/gsr-nvidia.conf" \
        "$prefix/share/man/man1/gpu-screen-recorder.1" \
        "$prefix/share/man/man1/gsr-cli.1" \
        "$prefix/share/man/man1/gsr-kms-server.1"
    rm -rf \
        "$prefix/share/gpu-screen-recorder" \
        "$prefix/share/licenses/gpu-screen-recorder"
fi

if [ "$mode" = user ]; then
    # install.sh puts the user unit here because systemd does not search
    # <prefix>/lib/systemd/user for user units.
    rm -f "$config_dir/systemd/user/gpu-screen-recorder.service"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi
fi

echo "Successfully uninstalled gpu-screen-recorder"
