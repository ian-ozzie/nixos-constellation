{
  nixpkgs,
}:
let
  inherit (nixpkgs) lib;

  makeMemberWith = import ./make-member.nix { inherit lib; };
  makeHostWith = import ./make-host.nix { inherit lib; };
  mergeSettings = import ./merge-settings.nix { inherit lib; };

  discoverDirs =
    dir:
    let
      entries = builtins.readDir dir;

      dirs = lib.filterAttrs (
        dirName: type: type == "directory" && builtins.pathExists (dir + "/${dirName}/default.nix")
      ) entries;
    in
    lib.mapAttrs (dirName: _: dir + "/${dirName}") dirs;

  mkHost =
    {
      inputs,
      self ? inputs.self or { },
      modules ? [ ],
      manifestDefaults ? { },
    }:
    path:
    makeHostWith {
      inherit
        inputs
        self
        modules
        manifestDefaults
        ;
    } (baseNameOf path) (import path inputs);
in
{
  inherit mkHost;

  mkHosts = args: path: lib.mapAttrs (_: mkHost args) (discoverDirs path);

  mkConstellation =
    {
      self,
      inputs,
      root ? self,
    }:
    let
      deploySettings = mergeSettings (public.deploy or { }) (private.deploy or { });
      discoverMembers = dir: lib.mapAttrs (_: path: import path inputs) (discoverDirs dir);
      domain = private.domain or public.domain;
      manifestDefaults = mergeSettings (public.manifestDefaults or { }) (private.manifestDefaults or { });
      manifests = lib.mapAttrs memberManifest members;
      memberNames = lib.unique (lib.attrNames publicMembers ++ lib.attrNames privateMembers);
      members = lib.genAttrs memberNames mergeMember;
      modules = (public.modules or [ ]) ++ (private.modules or [ ]);
      name = private.name or public.name;
      private = public.private or { };
      privateMembers = discoverFrom private "membersDir" discoverMembers;
      privateProjects = discoverFrom private "projectsDir" discoverProjects;
      privateUsers = discoverFrom private "usersDir" discoverDirs;
      projectNames = lib.unique (lib.attrNames publicProjects ++ lib.attrNames privateProjects);
      projectSource = projectName: projects.${projectName}.project or projectName;
      public = import (root + "/constellation.nix") inputs;
      publicMembers = discoverFrom public "membersDir" discoverMembers;
      publicProjects = discoverFrom public "projectsDir" discoverProjects;
      publicUsers = discoverFrom public "usersDir" discoverDirs;
      services = mergeSettings (public.services or { }) (private.services or { });
      userNames = lib.unique (lib.attrNames publicUsers ++ lib.attrNames privateUsers);

      constellationUsers =
        let
          users = lib.unique ((public.users or [ ]) ++ (private.users or [ ]));
          unknown = lib.filter (userName: !(userPaths ? ${userName})) users;
        in
        if unknown == [ ] then
          users
        else
          throw "Constellation '${name}': unknown users: ${lib.concatStringsSep ", " unknown}";

      discoverFrom =
        source: key: discover:
        if source ? ${key} then discover source.${key} else { };

      discoverProjects =
        dirs:
        lib.foldl' (
          projects: dir:
          let
            discovered = discoverDirs dir;
          in
          lib.foldl' (
            result: projectName:
            result // { ${projectName} = (result.${projectName} or [ ]) ++ [ discovered.${projectName} ]; }
          ) projects (lib.attrNames discovered)
        ) { } (lib.toList dirs);

      makeMember = makeMemberWith {
        inherit
          domain
          inputs
          manifests
          members
          modules
          name
          projectModules
          projectNetworks
          projects
          self
          services
          userModules
          ;
      };

      memberManifest =
        memberName: member:
        mergeSettings {
          identity.hostName = memberName;

          system =
            if member ? facterReport then (lib.importJSON member.facterReport).system else "x86_64-linux";
        } (mergeSettings manifestDefaults (member.manifest or { }));

      mergeMember =
        memberName:
        mergeSettings (publicMembers.${memberName} or { }) (privateMembers.${memberName} or { });

      projectAssignments =
        let
          assignments = lib.concatLists (
            lib.mapAttrsToList (
              projectName: project:
              lib.concatLists (
                lib.mapAttrsToList (
                  roleName: role:
                  if roleName == "common" then
                    throw "Project '${projectName}': 'common' is reserved and cannot be assigned as a role"
                  else
                    map (memberName: { inherit memberName projectName roleName; }) (lib.toList role)
                ) (project.roles or { })
              )
            ) projects
          );

          unknown = map (
            assignment: "${assignment.projectName}.${assignment.roleName} -> ${assignment.memberName}"
          ) (lib.filter (assignment: !(members ? ${assignment.memberName})) assignments);
        in
        if unknown == [ ] then
          assignments
        else
          throw "Constellation '${name}': unknown member assignments: ${lib.concatStringsSep ", " unknown}";

      projectDefinitions = lib.mapAttrs (
        projectName: project:
        map (
          path:
          import path {
            inherit project projectName;
            projectNetwork = projectNetworks.${projectName};
          }
        ) projectPaths.${projectSource projectName}
      ) projects;

      projectModules = lib.genAttrs memberNames (
        memberName:
        let
          assignments = lib.filter (assignment: assignment.memberName == memberName) projectAssignments;
          assignedProjects = lib.unique (map (assignment: assignment.projectName) assignments);

          commonModules = lib.concatMap (
            projectName: lib.catAttrs "common" projectDefinitions.${projectName}
          ) assignedProjects;

          roleModules = lib.concatMap (
            assignment: projectRole assignment.projectName assignment.roleName
          ) assignments;
        in
        commonModules ++ roleModules
      );

      projectNetworks = lib.mapAttrs (
        projectName: project:
        import ./project-network.nix {
          inherit
            lib
            manifests
            project
            projectName
            ;
        }
      ) projects;

      projectPaths = lib.genAttrs projectNames (
        projectName: (publicProjects.${projectName} or [ ]) ++ (privateProjects.${projectName} or [ ])
      );

      projectRole =
        projectName: roleName:
        let
          roles = lib.catAttrs roleName projectDefinitions.${projectName};
        in
        if roles != [ ] then
          roles
        else
          throw "Project '${projectName}': role '${roleName}' is not defined in ${
            lib.concatMapStringsSep ", " toString projectPaths.${projectSource projectName}
          }";

      projectSettings =
        let
          declared = mergeSettings (public.projects or { }) (private.projects or { });

          unknown = lib.filter (
            projectName: !(projectPaths ? ${declared.${projectName}.project or projectName})
          ) (lib.attrNames declared);
        in
        if unknown == [ ] then
          declared
        else
          throw "Constellation '${name}': unknown projects: ${lib.concatStringsSep ", " unknown}";

      projects = lib.mapAttrs (
        projectName: settings:
        let
          project = {
            inherit domain;

            subdomain = projectSource projectName;
          }
          // settings;
        in
        project
        // {
          hostName = project.hostName or "${project.subdomain}.${project.domain}";
        }
      ) projectSettings;

      userModules = lib.genAttrs memberNames (
        memberName:
        let
          users = lib.unique (constellationUsers ++ (members.${memberName}.users or [ ]));
          unknown = lib.filter (userName: !(userPaths ? ${userName})) users;
        in
        if unknown == [ ] then
          lib.concatMap (userName: userPaths.${userName}) users
        else
          throw "Member '${memberName}': unknown users: ${lib.concatStringsSep ", " unknown}"
      );

      userPaths = lib.genAttrs userNames (
        userName:
        lib.optional (publicUsers ? ${userName}) publicUsers.${userName}
        ++ lib.optional (privateUsers ? ${userName}) privateUsers.${userName}
      );
    in
    {
      nixosConfigurations = lib.mapAttrs makeMember members;

      inventory = lib.mapAttrs (_: project: {
        domain = project.hostName;

        roles = lib.mapAttrs (
          _: assignedMembers:
          map (memberName: {
            addresses = manifests.${memberName}.network.addresses or { };
            name = memberName;
          }) (lib.toList assignedMembers)
        ) (project.roles or { });
      }) projects;
    }
    // lib.optionalAttrs (inputs ? deploy-rs) {
      deploy = {
        nodes = lib.mapAttrs (_: member: {
          hostname = member.config.networking.hostName;

          profiles.system = {
            path = inputs.deploy-rs.lib.${member.pkgs.stdenv.hostPlatform.system}.activate.nixos member;
            user = "root";
          };
        }) self.nixosConfigurations;
      }
      // lib.optionalAttrs (deploySettings ? sshUser) {
        inherit (deploySettings) sshUser;
      };
    };
}
