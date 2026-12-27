#!/bin/sh
# Pack a serial shell without running any guest code on the build host.
set -eu
if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
  echo "usage: tools/demo.sh BUSYBOX" >&2
  exit 1
fi
case "$(LC_ALL=C file -bL "$1")" in
  "ELF 64-bit"*x86-64*static*) ;;
  *) echo "expected a static x86-64 Linux BusyBox executable" >&2; exit 1 ;;
esac

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/bin" "$dir/dev" "$dir/proc" "$dir/root" "$dir/tmp" "$dir/usr/bin"
cp -L "$1" "$dir/bin/busybox"
ln -s busybox "$dir/bin/sh"
cat > "$dir/init" <<'INIT'
#!/bin/sh
set -eu
export PATH=/bin:/usr/bin HOME=/root
/bin/busybox mount -t devtmpfs dev /dev
/bin/busybox mount -t devpts devpts /dev/pts
/bin/busybox mount -t proc proc /proc
/bin/busybox --install -s /usr/bin
# Open the serial terminal after mounting /dev so the shell has job control.
exec /bin/sh -i </dev/ttyS0 >/dev/ttyS0 2>&1
INIT
chmod 755 "$dir/bin/busybox" "$dir/init"

cd "$(dirname "$0")/.."
mkdir -p out
(cd "$dir" && find bin dev proc root tmp usr init -print | cpio -o -H newc) > "$dir/demo.cpio"
mv "$dir/demo.cpio" out/bernel-demo.cpio
