{
  lib,
}:
{
  inputs,
  modules,
  self,
  manifestDefaults ? { },
  extraModules ? [ ],
  specialArgs ? { },
}:
memberName: member:
let
  inherit (manifest) kind;

  mergeSettings = import ./merge-settings.nix { inherit lib; };

  manifest = mergeSettings {
    identity.hostName = memberName;
    system =
      if member ? facterReport then (lib.importJSON member.facterReport).system else "x86_64-linux";
  } (mergeSettings manifestDefaults (member.manifest or { }));

  kindModules =
    if kind == "container" then
      [
        {
          boot.isContainer = true;
        }
      ]
    else if kind == "host" then
      lib.optionals (member ? facterReport) [
        {
          hardware.facter.reportPath = member.facterReport;
        }
      ]
      ++ lib.optionals (member ? disko) [
        (inputs.disko or (throw "Member '${memberName}': the 'disko' flake input is required"))
        .nixosModules.disko

        member.disko
      ]
    else if kind == "nspawn" then
      [
        {
          boot.isNspawnContainer = true;
        }
      ]
    else
      throw "Member '${memberName}': unsupported 'kind': ${kind}";
in
lib.nixosSystem {
  modules = [
    {
      networking.hostName = lib.mkDefault manifest.identity.hostName;

      nixpkgs = {
        config.allowUnfree = manifest.allowUnfree;
        hostPlatform = manifest.system;
      };

      system = {
        configurationRevision = self.rev or self.dirtyRev or null;
        stateVersion =
          manifest.stateVersion or (throw "Member '${memberName}': 'manifest.stateVersion' is required");
      };
    }
  ]
  ++ kindModules
  ++ modules
  ++ (member.modules or [ ])
  ++ extraModules;

  specialArgs = {
    inherit
      inputs
      manifest
      memberName
      ;

  }
  // specialArgs;
}
