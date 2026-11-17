{
  lib,
}:
{
  domain,
  inputs,
  manifests,
  members,
  modules,
  name,
  projectModules,
  projectNetworks,
  projects,
  self,
  services,
  userModules,
}:
memberName: member:
import ./make-host.nix { inherit lib; }
  {
    inherit inputs modules self;

    extraModules = projectModules.${memberName} ++ userModules.${memberName};

    specialArgs.constellation = {
      inherit
        domain
        manifests
        members
        name
        projectNetworks
        projects
        services
        ;
    };
  }
  memberName
  (
    member
    // {
      manifest = manifests.${memberName};
    }
  )
