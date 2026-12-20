#!/usr/bin/env bash
set -euo pipefail

source_dir="${1:-}"
artifact_dir="${2:-}"
builder_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ -n "$source_dir" && -n "$artifact_dir" ]] || { echo "Usage: $0 <source> <artifact-dir>" >&2; exit 2; }
source_dir="$(cd "$source_dir" && pwd)"
mkdir -p "$artifact_dir"
artifact_dir="$(cd "$artifact_dir" && pwd)"
source "$source_dir/.builder-target"
target_dir="$source_dir/bin/targets/$TARGET/$SUBTARGET"

cp "$source_dir/.config" "$artifact_dir/firmware.config"
cp "$source_dir/.builder-target" "$artifact_dir/"
firmware_found=0
for source_file in "$target_dir"/*; do
	[[ -f "$source_file" ]] || continue
	case "${source_file##*/}" in
		*.apk|*.ipk) continue ;;
		*.bin|*.img|*.img.gz|*.itb|*.ubi|*.tar|*.tar.gz) firmware_found=1 ;;
	esac
	cp "$source_file" "$artifact_dir/"
done
(( firmware_found == 1 )) || { echo "No firmware image found in $target_dir" >&2; exit 1; }

cat > "$artifact_dir/BUILD-METADATA.txt" <<EOF
Builder version: $(tr -d '\r\n' < "$builder_root/VERSION")
Upstream repository: https://github.com/fanchmwrt/fanchmwrt
Upstream commit: $(git -C "$source_dir" rev-parse HEAD)
Build time UTC: $(date -u '+%Y-%m-%dT%H:%M:%SZ')
Target: $TARGET/$SUBTARGET/$PROFILE
Architecture: $ARCHITECTURE ($ARCH_PACKAGES)
EOF

cat > "$artifact_dir/UPGRADE-NOTES.txt" <<'EOF'
Upgrade policy:
- sysupgrade saves /etc configuration and the installed package manifest.
- external-overlay package files are migrated directly from the old disk upper,
  so they are not duplicated in the memory-backed sysupgrade archive.
- firmware-owned APK world and repository files are refreshed from /rom on first boot.
- downloads.openwrt.org is replaced with mirrors.cernet.edu.cn/openwrt.
- the external /overlay mount is re-enabled before the activation reboot.
- at most one enabled /overlay mount is allowed; disabled internal-overlay entries are ignored.
- an active standard extroot with a uniquely matching UUID is re-enabled automatically if its fstab flag is 0.
- active extroot UUID state is recorded on the external filesystem and checked again before migration.
- an invalid, missing, or non-unique configured UUID stops migration instead of falling back to /dev/sdX.
- old external upper/work directories are kept until package restoration succeeds.
- packages already present in the new firmware manifest are authoritative and are not restored from the old upper.
- packages absent from the new firmware are retained without importing the old APK database.
- retained packages are re-registered from repositories only when the old and new package origins match.
- packages with missing or changed origins are installed only from the preserved APK cache.
- user packages come from the old sysupgrade manifest's overlay entries plus retained APK database records.
- the old world and its raw version/checksum constraints are never merged or used for automatic installs.
- unowned regular files and symlinks are restored only when the new root has no matching path and
  the path was not registered to an old package replaced by the new firmware.
- failed migrations retain backups for rollback; successful migrations remove them.
- upgrades keep the external overlay mounted: /etc/init.d/extroot-post-upgrade repairs a reset
  fstab entry and merges the overlay-only packages into the firmware apk database once at boot.
- the migration helper is no longer shipped; it disabled extroot before sysupgrade and could
  leave the fstab entry disabled when the upgrade failed.
EOF
