#!/bin/sh -e

script_dir=$(dirname "$0")
cd "$script_dir"

usage() {
    cat <<EOF
Usage: $0 [--help]

Build and install GPU Screen Recorder from source.

The default prefix is ~/.local for a normal user and /usr when run as root.
/usr/local is never used because it is reserved for software installed by the
local administrator.

Environment variables:
  PREFIX      Install prefix (default: ~/.local, or /usr when run as root)
  BUILD_DIR   Build directory (default: build-local for per-user, build for system)
  DESTDIR     Stage the install under this directory (useful for packaging)

Examples:
  ./install.sh                                 # per-user install in ~/.local
  PREFIX=/usr sudo ./install.sh                # system-wide install in /usr
  DESTDIR=/tmp/pkg PREFIX=/usr ./install.sh    # staged install
EOF
}

case "${1:-}" in
    "") ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 1 ;;
esac

uid=$(id -u)
destdir="${DESTDIR:-}"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"

if [ -n "$destdir" ]; then
    prefix="${PREFIX:-/usr}"
elif [ "$uid" -eq 0 ]; then
    prefix="${PREFIX:-/usr}"
else
    prefix="${PREFIX:-$HOME/.local}"
fi

case "$prefix" in
    /usr/local|/usr/local/)
        echo "Refusing to install to /usr/local: it is reserved for software installed by the local administrator." >&2
        echo "Use the default ~/.local (per-user) or PREFIX=/usr (system-wide)." >&2
        exit 1
        ;;
esac

if [ -n "$destdir" ]; then
    mode=staging
elif [ "$uid" -eq 0 ]; then
    mode=system
else
    mode=user
fi

# Use separate build directories so a system install run with sudo does not
# leave root-owned files in the build directory used by a per-user install
if [ "$mode" = user ]; then
    build_dir="${BUILD_DIR:-build-local}"
else
    build_dir="${BUILD_DIR:-build}"
fi

if [ -d "$build_dir" ]; then
    if [ ! -w "$build_dir" ]; then
        echo "Build directory '$build_dir' is not writable by $(id -un)." >&2
        echo "It may have been created by a system install run with sudo." >&2
        echo "Use a different directory, for example: BUILD_DIR=build-local $0" >&2
        exit 1
    fi
else
    build_parent=$(dirname "$build_dir")
    if [ ! -d "$build_parent" ] || [ ! -w "$build_parent" ]; then
        echo "Cannot create build directory '$build_dir': '$build_parent' is not writable by $(id -un)." >&2
        exit 1
    fi
fi

if [ "$mode" = user ]; then
    case "$prefix" in
        "$HOME"|"$HOME"/*) ;;
        *)
            echo "Installing to $prefix requires root." >&2
            echo "Run: PREFIX=$prefix sudo $0" >&2
            echo "Or use the default per-user prefix: $HOME/.local" >&2
            exit 1
            ;;
    esac
    echo "Installing GPU Screen Recorder to $prefix"
elif [ "$mode" = system ]; then
    if [ "$prefix" = "/usr" ] || [ "$prefix" = "/usr/" ]; then
        echo "Warning: installing directly into /usr bypasses your package manager." >&2
        echo "Prefer your distribution package or the AUR package when possible." >&2
    fi
    echo "Installing GPU Screen Recorder system-wide to $prefix"
else
    echo "Staging GPU Screen Recorder to $destdir (prefix $prefix)"
fi

meson_args="--prefix=$prefix --buildtype=release -Dstrip=true"

if [ "$mode" = user ]; then
    # A per-user install must not install system services, and file capabilities
    # cannot be applied to binaries in user-writable directories.
    meson_args="$meson_args -Dsystemd=false -Dcapabilities=false -Dnvidia_suspend_fix=false"
elif [ "$mode" = staging ]; then
    # The package's install script sets file capabilities after installation.
    meson_args="$meson_args -Dcapabilities=false"
fi

if [ -d "$build_dir" ]; then
    meson setup --reconfigure "$build_dir" $meson_args
else
    meson setup "$build_dir" $meson_args
fi

ninja -C "$build_dir"

if [ "$mode" = staging ]; then
    meson install -C "$build_dir" --destdir "$destdir"
else
    meson install -C "$build_dir"
fi

if [ "$mode" = user ]; then
    # meson installs the unit to <prefix>/lib/systemd/user, which systemd does
    # not search for user units. Install it where systemd actually looks.
    install -Dm644 extra/gpu-screen-recorder.service \
        "$config_dir/systemd/user/gpu-screen-recorder.service"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi

    echo
    echo "Notes:"
    echo "  - gsr-kms-server did not receive cap_sys_admin because it is in a"
    echo "    user-writable directory. Use 'gpu-screen-recorder -w portal ...'"
    echo "    for monitor capture, or install system-wide for KMS capture."
    echo "  - The NVIDIA suspend workaround was not installed. To install it"
    echo "    system-wide, run:"
    echo "      sudo install -Dm644 extra/gsr-nvidia.conf /etc/modprobe.d/gsr-nvidia.conf"
fi

echo
echo "Successfully installed gpu-screen-recorder"
