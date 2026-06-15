# nix-darwin module: re-stamp the IRON os_eligibility domain on every
# `darwin-rebuild switch`.
#
# Why an activation script and not a LaunchDaemon: /private/var/db/os_eligibility
# is TCC-protected (Full Disk Access), not SIP-restricted. A LaunchDaemon binary
# has no FDA grant, so it gets EPERM even as root. Activation runs as root under
# the interactive `darwin-rebuild` you launch from Terminal, which HAS FDA; the
# grant is inherited down the process tree, so the write succeeds.
#
# The patch body runs in a subshell so its `set -euo pipefail` and early `exit`
# (used to skip when already eligible) cannot abort the rest of activation.
{ lib, ... }:
{
  system.activationScripts.postActivation.text = lib.mkAfter ''
    ( ${builtins.readFile ../scripts/patch-eligibility.sh} )
  '';
}
