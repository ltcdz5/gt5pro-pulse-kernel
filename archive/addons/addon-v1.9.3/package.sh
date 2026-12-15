#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
make clean
make CC="${CC:-aarch64-linux-gnu-gcc}" CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
make host
./bin/pulse-reclaim-host --self-test
cp bin/pulse-reclaim-aarch64 bin/pulse-reclaim
chmod 0755 bin/pulse-reclaim

rm -f Pulse-Kernel-Addon-v1.9.3.zip
zip -X -r Pulse-Kernel-Addon-v1.9.3.zip \
  module.prop README.md post-fs-data.sh service.sh customize.sh uninstall.sh \
  control.sh action.sh nirvana.awk osense.awk profiles.sh \
  bin/pulse-reclaim config webroot >/dev/null
sha256sum Pulse-Kernel-Addon-v1.9.3.zip bin/pulse-reclaim-aarch64
