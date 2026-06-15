{
  description = "Mac-side iPhone Mirroring EU eligibility patch (IRON os_eligibility domain)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      forAll = nixpkgs.lib.genAttrs systems;
    in
    {
      # nix-darwin module — add to your darwinConfiguration's imports.
      darwinModules.default = ./modules/darwin.nix;

      # `nix run github:<you>/iphone-mirroring-bypass` — runs the patch once.
      # Must be invoked from a Terminal that has Full Disk Access (see README).
      packages = forAll (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.writeShellApplication {
            name = "iphone-mirroring-bypass";
            text = builtins.readFile ./scripts/patch-eligibility.sh;
          };
        }
      );

      apps = forAll (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.default}/bin/iphone-mirroring-bypass";
        };
      });

      formatter = forAll (system: nixpkgs.legacyPackages.${system}.nixfmt-rfc-style);
    };
}
