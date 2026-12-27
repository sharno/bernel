#!/bin/sh
# Each example must be rejected by Blood for the stated reason. A separate package
# copy keeps the invalid definitions out of regular builds and editor checks.
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cp -R kernel io metal package.blood package.lock "$dir/"
cd "$dir"
blood check --no-color

reject() {
  cat > kernel/contract.blood
  if blood check --no-color > diagnostic 2>&1; then
    echo "FAIL $1 was accepted" >&2
    exit 1
  fi
  if ! awk -v code="$2:" '$2 == "rejected" && $3 == code && index($0, "kernel/contract.blood:") { found = 1 }
      END { exit !found }' diagnostic; then
    echo "FAIL $1 expected $2" >&2
    cat diagnostic >&2
    exit 1
  fi
  echo "ok   $1 ($2)"
}

reject lost-file linear_not_consumed <<'BLOOD'
namespace bernel.scalar
priv fn forget(move file: FileUse) {}
BLOOD

reject failed-preparation linear_not_consumed <<'BLOOD'
namespace bernel.scalar
priv fn abandon(move file: FileUse, position: Position) needs { DescriptorIo } fails { bernel.Errno } {
    let _ = checked_buffer(file, 0, 1, position)?
    release_file(move file)
}
BLOOD

reject double-release use_after_move <<'BLOOD'
namespace bernel.scalar
priv fn twice(move file: FileUse) needs { DescriptorIo } {
    release_file(move file)
    release_file(move file)
}
BLOOD

reject unprepared-transfer type_mismatch <<'BLOOD'
namespace bernel.scalar
priv fn skip(move file: FileUse) needs { DescriptorIo } {
    let _ = transfer_io(move file, .Read)
}
BLOOD

reject repeated-transfer use_after_move <<'BLOOD'
namespace bernel.scalar
priv fn repeat(move ready: ReadyIo) needs { DescriptorIo } {
    let _ = transfer_io(move ready, .Read)
    let _ = transfer_io(move ready, .Write)
}
BLOOD

reject drop-borrow type_mismatch <<'BLOOD'
namespace bernel.scalar
priv fn drop_address(address: u64) needs { DescriptorIo } {
    DescriptorIo.drop_reference(address)
}
BLOOD

reject undeclared-hardware service_wiring <<'BLOOD'
namespace bernel.scalar
priv fn bypass() -> u64 needs { DescriptorIo } { bernel.this_process() }
BLOOD

reject unchecked-offset privacy_violation <<'BLOOD'
namespace bernel
priv fn unchecked() -> bernel.scalar.Offset { bernel.scalar.Offset { bytes: NONE } }
BLOOD

# A separate source file cannot even resolve the private FileUse type.
reject forged-borrow unbound_name <<'BLOOD'
namespace bernel
priv fn forge() -> bernel.scalar.FileUse { bernel.scalar.FileUse.Borrowed { address: 0 } }
BLOOD

reject missing-unlock linear_not_consumed <<'BLOOD'
namespace bernel
priv fn leak_lock() needs { Hw } {
    let tree = bernel.tree.lock()
    let _ = mounts_first(tree.mounts)
}
BLOOD

reject double-unlock use_after_move <<'BLOOD'
namespace bernel
priv fn unlock_twice() needs { Hw } {
    let tree = bernel.tree.lock()
    bernel.tree.unlock(move tree)
    bernel.tree.unlock(move tree)
}
BLOOD

reject mutate-after-unlock use_after_move <<'BLOOD'
namespace bernel
priv fn late_link(m: u64) needs { Hw } {
    let tree = bernel.tree.lock()
    bernel.tree.unlock(move tree)
    mount_link(tree, m)
}
BLOOD

reject rename-only-update type_mismatch <<'BLOOD'
namespace bernel
priv fn partial_lock(m: u64) needs { Hw } {
    let names = bernel.tree.names()
    mount_unlink(names, m)
    bernel.tree.release(move names)
}
BLOOD

reject wrong-drain-guard type_mismatch <<'BLOOD'
namespace bernel
priv fn wrong_guard() needs { Hw } {
    let mounts = bernel.tree.mounts()
    drain_pending(mounts)
    bernel.tree.release(move mounts)
}
BLOOD

reject forged-guard privacy_violation <<'BLOOD'
namespace bernel
priv fn forge() -> bernel.tree.Guard<bernel.tree.Mounts> {
    bernel.tree.Guard<bernel.tree.Mounts> { address: 0 }
}
BLOOD

reject reversed-tree-locks privacy_violation <<'BLOOD'
namespace bernel
priv fn reversed() -> bernel.tree.Locked needs { Hw } {
    let mounts = bernel.tree.mounts()
    let names = bernel.tree.names()
    bernel.tree.Locked { names: move names, mounts: move mounts }
}
BLOOD
