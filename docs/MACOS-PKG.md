# Agent Authority macOS packaging

The packaging controller is separate from the reviewed SwiftUI product.
Use a clean checkout of the exact product revision in `product/` beside
the reviewed controller checkout `control/`. Run from their parent directory
with a new output directory name reserved for `shipping/`. The builder creates
this directory and refuses to reuse it.

* Apple Silicon uses the manual `aa-public-arm.yml` workflow on the default
  branch. Select macos-15, macos-26 or xcode-27 for one native ARM run. Wait for the
  previous attempt to finish before changing runners. The upload allowlist
  has one ARM64 PKG and SHA256SUMS.
* Intel uses the authorized local Intel iMac slot only. The command is
  `python3.12 -IB control/scripts/aa_public.py intel`. The process checks
  the CPU vendor and rejects CI. GitHub native test jobs produce no installer.

Both paths verify the source revision, Python archive, Mach-O slices and app
signature. The script packages only Agent Authority.app under /Applications
with relocation disabled and no installer scripts. It checks the expanded
payload against staged files, validates the BOM, verifies the restored
signature and exercises the bundled Python runtime as an unprivileged user.
The PKG is unsigned. The app signature is ad hoc. Neither is notarized.

Before release, independently verify the SHA-256, BOM and bundle. In an
approved disposable Mac environment test installation, upgrade and rollback.
Open the app as a standard user and confirm that existing profiles remain
intact. Record any Gatekeeper restriction. Never bypass it. These live
checks are separate from archive verification.

Publish only the checked architecture-specific PKG and its checksums in a
dedicated release pinned to the product revision. Keep both architectures
and the existing Apple Silicon ZIP available until separately reviewed.
After anonymous download and digest comparison, add the approved tag, exact
filename and SHA-256 to scripts/macos-downloads.json through review. The README
workflow checks GitHub metadata and downloads the bytes anonymously before
linking either architecture. Historical app archives are excluded from both current Mac slots.
