{
  description = "A constellation flake example";

  inputs = {
    constellation.url = "path:../";
    dev-tools.follows = "constellation/dev-tools";
    nixpkgs.follows = "constellation/nixpkgs";
    secrets.url = "path:./secrets";

    disko = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:nix-community/disko";
    };

    home-manager = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:nix-community/home-manager/master";
    };

    nixos-hardware = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:nixos/nixos-hardware";
    };

    ozzie-lab = {
      inputs.dev-tools.follows = "dev-tools";
      url = "github:ian-ozzie/nixos-lab";
    };

    sops-nix = {
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:Mic92/sops-nix";
    };
  };

  outputs =
    { self, constellation, ... }@inputs:
    let
      args = {
        inherit self inputs;

        manifestDefaults = {
          allowUnfree = false;
          stateVersion = "26.05";
        };
      };

      cluster = constellation.lib.mkConstellation {
        inherit self inputs;
      };
    in
    cluster
    // {
      lib.nspawnMembers = builtins.filter (
        name: self.nixosConfigurations.${name}.config.boot.isNspawnContainer
      ) (builtins.attrNames self.nixosConfigurations);

      nixosModules = import ./modules;

      nixosConfigurations =
        cluster.nixosConfigurations
        // constellation.lib.mkHosts args ./hosts
        // {
          host-baz = constellation.lib.mkHost args ./host-baz;
        };

      checks.x86_64-linux = builtins.mapAttrs (
        _: member: member.config.system.build.toplevel
      ) self.nixosConfigurations;
    };
}
