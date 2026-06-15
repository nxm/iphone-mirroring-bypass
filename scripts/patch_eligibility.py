#!/usr/bin/env python3
"""Mark the macOS "IRON" os_eligibility domain eligible so iPhone Mirroring
stops reporting "not available in your country or region" on the Mac side.

Python port of patch-eligibility.sh — same writes, same flag handling.

Runs as root. Must execute in a process that has Full Disk Access (a Terminal
you granted FDA, or a nix-darwin activation script launched from such a
Terminal). /private/var/db/os_eligibility is TCC-protected, so a bare launchd
daemon — even as root — gets EPERM. See README.

IMPORTANT: this only patches the Mac. iOS 26 region-locks the pairing on the
iPhone too (SFAuthenticationErrorCodeRegionLocked), so on an EU iPhone this
alone does NOT enable mirroring. Read the README before expecting it to work.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

PLIST = Path("/private/var/db/os_eligibility/eligibility.plist")

DOMAIN = "OS_ELIGIBILITY_DOMAIN_IRON"

# os_eligibility_answer_t: 4 = eligible, 2 = ineligible.
ANSWER_ELIGIBLE = 4
# status inputs: 3 = satisfied, 2 = blocked.
INPUT_SATISFIED = 3

PLUTIL = "/usr/bin/plutil"
CHFLAGS = "/usr/bin/chflags"


def log(msg: str) -> None:
    print(f"iphone-mirroring-bypass: {msg}", file=sys.stderr)


def plutil_extract(keypath: str) -> str | None:
    """Read a raw plist value, or None if the key is absent."""
    proc = subprocess.run(
        [PLUTIL, "-extract", keypath, "raw", str(PLIST)],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout.strip()


def plutil_replace_int(keypath: str, value: int) -> None:
    subprocess.run(
        [PLUTIL, "-replace", keypath, "-integer", str(value), str(PLIST)],
        check=True,
    )


def chflags(flag: str) -> None:
    # uchg toggling is best-effort, mirroring the `|| true` in the shell script:
    # a missing flag or transient EPERM must not abort the patch.
    subprocess.run([CHFLAGS, flag, str(PLIST)], check=False)


def main() -> int:
    if not PLIST.is_file():
        log(f"{PLIST} not found, nothing to do")
        return 0

    # Skip if already eligible to avoid clearing/re-setting the immutable flag.
    current = plutil_extract(f"{DOMAIN}.os_eligibility_answer_t")
    if current == str(ANSWER_ELIGIBLE):
        log(f"{DOMAIN} already eligible")
        return 0

    log(f"stamping {DOMAIN} eligible")

    # The plist is root-owned with a uchg immutable flag; clear it, patch, re-set.
    chflags("nouchg")
    try:
        plutil_replace_int(f"{DOMAIN}.os_eligibility_answer_t", ANSWER_ELIGIBLE)
        plutil_replace_int(
            f"{DOMAIN}.status.OS_ELIGIBILITY_INPUT_COUNTRY_BILLING", INPUT_SATISFIED
        )
        plutil_replace_int(
            f"{DOMAIN}.status.OS_ELIGIBILITY_INPUT_COUNTRY_LOCATION", INPUT_SATISFIED
        )
    finally:
        chflags("uchg")

    log("done")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
