#!/bin/sh -e

script_dir=$(dirname "$0")
cd "$script_dir"

prefix="${PREFIX:-$HOME/.local}"
build_dir="${BUILD_DIR:-build-local}"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}"

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this script as your normal user, not as root." >&2
    echo "For a system-wide install use ./install.sh instead." >&2
    exit 1
fi

echo "Installing GPU Screen Recorder to $prefix"

if [ -d "$build_dir" ]; then
    meson setup --reconfigure "$build_dir" \
        --prefix="$prefix" \
        --buildtype=release \
        -Dstrip=true \
        -Dsystemd=false \
        -Dnvidia_suspend_fix=false \
        -Dcapabilities=false
else
    meson setup "$build_dir" \
        --prefix="$prefix" \
        --buildtype=release \
        -Dstrip=true \
        -Dsystemd=false \
        -Dnvidia_suspend_fix=false \
        -Dcapabilities=false
fi

ninja -C "$build_dir"
ninja -C "$build_dir" install

# meson installs the user service to <prefix>/lib/systemd/user, which is not in
# systemd's user unit search path. Install it where systemd actually looks.
install -Dm644 extra/gpu-screen-recorder.service \
    "$config_dir/systemd/user/gpu-screen-recorder.service"
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
fi

echo
echo "Installed to $prefix/bin"
echo
echo "Notes:"
echo "  - gsr-kms-server did not receive cap_sys_admin because it is in a user-writable"
echo "    directory. Use 'gpu-screen-recorder -w portal ...' for monitor capture, or"
echo "    install system-wide with ./install.sh if you need KMS capture."
echo "  - The NVIDIA suspend workaround was not installed. To install it system-wide:"
echo "      sudo install -Dm644 extra/gsr-nvidia.conf /etc/modprobe.d/gsr-nvidia.conf"
