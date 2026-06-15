# iPhone Mirroring EU bypass (Mac side)

Patches the macOS `os_eligibility` database so the **Mac** stops blocking
iPhone Mirroring with *"not available in your country or region."*

> [!WARNING]
> **This is only half the gate, and on iOS 26 the other half is on your iPhone.**
> Patching the Mac makes the Mac report itself eligible — verified — but the
> iPhone now region-locks the pairing handshake itself and rejects the Mac with
> `SFAuthenticationErrorCodeRegionLocked`. On an EU iPhone, this patch alone will
> **not** get you a working mirror. See [Does this actually work?](#does-this-actually-work).
> It's published as an accurate, reproducible record of the Mac-side mechanism
> and as the working half should the phone ever be unlocked.

Tested on macOS 26.4.1 (Tahoe), Apple Silicon.

---

## Does this actually work?

Short answer: **on macOS 26 + iOS 26, no — not on its own.** Here's exactly why,
from reverse-engineering the live launch.

The app (`/System/Applications/iPhone Mirroring.app`) runs an ordered checklist.
With this patch applied, the Mac-side checks all pass:

```
[screensharing:eligibility] Device is eligible for iPhone Mirroring   ← patch works
1.1 Checking if Mac is supported
1.2 Checking if Mac is eligible            ← PASS (was the old failure point)
1.3 Checking if Mac is restricted by profile
2.  Checking if iCloud is signed in
...
5.  Checking if Replicator has a device paired   ← iPhone present
11. Checking if the paired device is paired for unlock
```

Then the **iPhone** is asked to trust the Mac, and it throws the block back over
the encrypted authentication channel:

```
[ScreenSharingKit] Failed to trust paired iPhone with error:
  Error Domain=com.apple.sharing.authentication Code=35
  "Remote device threw an error: SFAuthenticationErrorCodeRegionLocked"
[ScreenSharingTelemetry] Error Domain=ScreenSharingKit.RemoteAuthenticationError Code=14
→ "iPhone Mirroring cannot be set up because it is not available in your country or region."
```

`Remote device threw an error` = the **iPhone**, not the Mac. Older Mac-only
patches worked because Apple used to gate only the Mac. On macOS/iOS 26 the
region check also lives on the phone, is evaluated locally on iOS, and is signed
into the auth response — so it **cannot be spoofed from the Mac**.

### What it would take to fully bypass (all phone-side, all impractical)

- Patch the **iPhone's** `os_eligibility` the same way → needs filesystem root →
  **jailbreak**. No public jailbreak exists for iOS 26.
- Set the iPhone's **Apple Account region** to a non-EU country (e.g. US). Heavy
  collateral (App Store / payments), and the on-device precise-location input may
  still flag EU.

There is no clean lever on the Mac. This repo does the Mac half correctly and
stops there.

---

## What the patch does

`os_eligibility` keeps a plist of feature "domains" at
`/private/var/db/os_eligibility/eligibility.plist`. iPhone Mirroring's domain is
`OS_ELIGIBILITY_DOMAIN_IRON`. EU devices get it marked ineligible. The patch sets:

| Key | From | To | Meaning |
| --- | --- | --- | --- |
| `OS_ELIGIBILITY_DOMAIN_IRON.os_eligibility_answer_t` | `2` | `4` | ineligible → eligible |
| `…status.OS_ELIGIBILITY_INPUT_COUNTRY_BILLING` | `2` | `3` | blocked → satisfied |
| `…status.OS_ELIGIBILITY_INPUT_COUNTRY_LOCATION` | `2` | `3` | blocked → satisfied |

The file is root-owned and carries a `uchg` immutable flag, so the script clears
the flag, patches, and re-sets it.

### Why it needs Full Disk Access

`/private/var/db/os_eligibility` is **TCC-protected** (not SIP-restricted). A
process without Full Disk Access — *including a root launchd daemon* — gets
`Operation not permitted`. A Terminal you've granted FDA, and any process it
spawns (including `sudo` and a `darwin-rebuild` activation script), inherits the
grant. That's why this ships as an activation script / a script you run by hand
from an FDA Terminal, **not** as a background daemon.

---

## Usage — with Nix

### One-off run

From a Terminal that has **Full Disk Access** (System Settings → Privacy &
Security → Full Disk Access → add your terminal app):

```bash
sudo nix run github:nxm/iphone-mirroring-bypass
```

### Persistent (nix-darwin)

Re-stamps on every `darwin-rebuild switch` (the OS reverts the value on updates).

```nix
# flake.nix
{
  inputs.iphone-mirroring-bypass.url = "github:nxm/iphone-mirroring-bypass";

  outputs = { nixpkgs, nix-darwin, iphone-mirroring-bypass, ... }: {
    darwinConfigurations."YOUR-HOST" = nix-darwin.lib.darwinSystem {
      modules = [
        iphone-mirroring-bypass.darwinModules.default
        # ...your config
      ];
    };
  };
}
```

```bash
darwin-rebuild switch --flake .#YOUR-HOST
```

Run `darwin-rebuild` from your FDA Terminal — the activation script inherits the
grant. If a macOS update reverts the value between switches, just switch again.

---

## Usage — without Nix

You only need the one script.

```bash
git clone https://github.com/nxm/iphone-mirroring-bypass
cd iphone-mirroring-bypass

# Run from a Terminal that has Full Disk Access (see note below), with sudo:
sudo bash scripts/patch-eligibility.sh

# …or the Python port (stdlib only, no deps — same writes, same flag handling):
sudo python3 scripts/patch_eligibility.py
```

Then quit and reopen iPhone Mirroring.

### Granting Full Disk Access to your terminal

1. **System Settings → Privacy & Security → Full Disk Access**.
2. Add (and enable) your terminal app — Terminal.app, iTerm, Ghostty, etc.
3. **Fully quit and reopen** the terminal so the grant takes effect.

Without this you'll see `chflags: Operation not permitted` / `you don't have
permission` even under `sudo` — that's TCC, not file permissions.

### Making it stick without Nix (optional)

macOS rewrites the value on OS updates, and a plain LaunchDaemon can't re-apply
it (no FDA — see above). Simplest options:

- Re-run `sudo bash scripts/patch-eligibility.sh` after each macOS update, **or**
- Install the script at a **stable path** (e.g. `/usr/local/bin/`), grant *that
  file* Full Disk Access in System Settings, and drive it from a LaunchDaemon.
  A stable path keeps the FDA grant valid across runs. (A Nix-store path changes
  every rebuild, which is exactly why the Nix module uses an activation script
  instead.)

---

## Verifying / reverting

Check the current state:

```bash
plutil -extract OS_ELIGIBILITY_DOMAIN_IRON.os_eligibility_answer_t raw \
  /private/var/db/os_eligibility/eligibility.plist     # 4 = eligible, 2 = ineligible
```

Revert (let the OS recompute it): remove the module / stop running the script;
macOS rewrites `eligibility.plist` from your real region on the next eligibility
recompute or OS update. To force it back immediately:

```bash
sudo chflags nouchg /private/var/db/os_eligibility/eligibility.plist
sudo plutil -replace OS_ELIGIBILITY_DOMAIN_IRON.os_eligibility_answer_t -integer 2 \
  /private/var/db/os_eligibility/eligibility.plist
```

---

## How it was found

- `strings` / `otool -L` on `iPhone Mirroring.app`, `ScreenContinuityUI`,
  `eligibilityd` → identified the `os_eligibility` plist read path, the IRON
  domain, and the `eligibilityd` recompute logic.
- `log stream` while launching the app → captured the ordered checklist, the
  passing Mac eligibility, and the decisive remote error
  `SFAuthenticationErrorCodeRegionLocked`.

## Disclaimer

For personal interoperability/research on your own devices. Editing system
databases is at your own risk. Apple gates iPhone Mirroring in the EU under the
DMA; this does not change what Apple ships server-side or on iOS.
