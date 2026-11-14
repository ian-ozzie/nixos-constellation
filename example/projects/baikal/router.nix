{
  project,
  projectNetwork,
  ...
}:
{
  lib,
  memberName,
  ...
}:
let
  inherit (project) hostName;

  urlAddress = address: if lib.hasInfix ":" address then "[${address}]" else address;

  upstreams = map (address: "${urlAddress address}:8080") (
    projectNetwork.addresses "backend" project.roles.php
  );
in
{
  ozzie.lab.caddy = {
    enable = true;

    sites.${hostName} = {
      inherit upstreams;

      proxyConfig = "lb_policy cookie";

      listenAddresses = [
        (projectNetwork.address "frontend" memberName)
      ];
    };
  };
}
