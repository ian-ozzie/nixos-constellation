inputs:
let
  private = inputs.secrets.constellation inputs;
in
{
  inherit private;

  domain = "example.test";
  name = "example";

  membersDir = ./members;
  usersDir = ./users;

  manifestDefaults = {
    allowUnfree = false;
    kind = "nspawn";
  };

  modules = [
    inputs.constellation.nixosModules.default
    inputs.ozzie-lab.nixosModules.default
    inputs.self.nixosModules.default

    {
      ozzie.constellation = {
        hosts = {
          enable = true;
          network = "lan";
        };

        syncthing = {
          enable = true;
          networks = [ "lan" ];
        };
      };
    }
  ];

  projects = {
    baikal = {
      domain = "example.test"; # Default to constellation.domain when absent
      subdomain = "baikal"; # Defaults to the source project name

      networks = {
        frontend = "lan";
        backend = "lan";
      };

      roles = {
        monitor = "monitor";
        mysql = "foo";
        router = "baz";

        php = [
          "bar"
          "private"
        ];
      };
    };

    baikal-dev = {
      hostName = "example.com"; # Explicitly use example.com rather than subdomain.domain
      project = "baikal";

      networks = {
        frontend = "lan";
        backend = "internal";
      };

      roles = {
        mysql = "dev-vm";
        router = "dev-vm";
        php = "dev-vm";
      };
    };

    git = {
      domain = "local.test";
      project = "forgejo";

      networks = {
        backend = "lan";
        frontend = "lan";
      };

      roles = {
        app = "dev-vm";
        mysql = "dev-vm";
        router = "dev-vm";
      };
    };
  };

  projectsDir = [
    ./projects
    (inputs.ozzie-lab + "/projects")
  ];

  services = {
    syncthing = {
      devices = {
        "iPhone" = {
          id = "E3W5VFW-3ABWPKI-MONGVOH-OFHA6IT-OWDY25V-UFLYC6J-P2IZU3Z-D2YPEQF";
        };
      };

      folders = {
        "04b95b8c-050c-4861-a22a-409b363cd8fc" = {
          enable = true;
          label = "Books";
          ignorePatterns = [ "#include .ignore" ];
          path = "/data/files/books";
          type = "sendreceive";

          devices = [
            "bar"
            "foo"
            "iPhone"
            "laptop"
          ];
        };
      };
    };
  };

  users = [
    "deploy"
  ];
}
