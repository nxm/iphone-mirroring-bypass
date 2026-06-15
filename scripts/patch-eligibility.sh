#!/usr/bin/env bash
#
# Mark the macOS "IRON" os_eligibility domain as eligible so iPhone Mirroring
# stops reporting "not available in your country or region" on the Mac side.
#
# Runs as root. Must execute in a process that has Full Disk Access (a Terminal
# you granted FDA, or a nix-darwin activation script launched from such a
# Terminal). /private/var/db/os_eligibility is TCC-protected, so a bare launchd
# daemon — even as root — gets EPERM. See README.
#
# IMPORTANT: this only patches the Mac. iOS 26 region-locks the pairing on the
# iPhone too (SFAuthenticationErrorCodeRegionLocked), so on an EU iPhone this
# alone does NOT enable mirroring. Read the README before expecting it to work.
set -euo pipefail

plist=/private/var/db/os_eligibility/eligibility.plist

# os_eligibility_answer_t: 4 = eligible, 2 = ineligible.
# status inputs: 3 = satisfied, 2 = blocked.
answer_eligible=4
input_satisfied=3
domain=OS_ELIGIBILITY_DOMAIN_IRON

if [ ! -f "$plist" ]; then
  echo "iphone-mirroring-bypass: $plist not found, nothing to do" >&2
  exit 0
fi

# Skip if already eligible to avoid clearing/re-setting the immutable flag.
current="$(/usr/bin/plutil -extract "$domain.os_eligibility_answer_t" raw "$plist" 2>/dev/null || echo "")"
if [ "$current" = "$answer_eligible" ]; then
  echo "iphone-mirroring-bypass: $domain already eligible" >&2
  exit 0
fi

echo "iphone-mirroring-bypass: stamping $domain eligible" >&2

# The plist is root-owned with a uchg immutable flag; clear it, patch, re-set.
/usr/bin/chflags nouchg "$plist" || true
/usr/bin/plutil -replace "$domain.os_eligibility_answer_t" -integer "$answer_eligible" "$plist"
/usr/bin/plutil -replace "$domain.status.OS_ELIGIBILITY_INPUT_COUNTRY_BILLING" -integer "$input_satisfied" "$plist"
/usr/bin/plutil -replace "$domain.status.OS_ELIGIBILITY_INPUT_COUNTRY_LOCATION" -integer "$input_satisfied" "$plist"
/usr/bin/chflags uchg "$plist" || true

echo "iphone-mirroring-bypass: done" >&2
