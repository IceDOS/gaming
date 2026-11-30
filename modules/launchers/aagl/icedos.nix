{
  cfg ? config,
  config,
  lib,
  icedosLib,
  ...
}:

{
  options.icedos.gaming.aagl =
    let
      inherit (lib) importTOML;

      inherit (icedosLib)
        mkStrListOption
        ;

      inherit ((importTOML ./config.toml).icedos.gaming.aagl)
        launchers
        ;
    in
    {
      launchers = mkStrListOption { default = launchers; };
    };

  # AAGL is only pulled in when a launcher is configured.
  inputs = lib.optionalAttrs (cfg.gaming.aagl.launchers != [ ]) {
    aagl = {
      url = "github:ezKEa/aagl-gtk-on-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs.nixosModules =
    { inputs, ... }:
    lib.optionals (inputs ? aagl) [
      inputs.aagl.nixosModules.default
      (
        {
          config,
          ...
        }:
        let
          inherit (config.icedos.gaming.aagl) launchers;
        in
        {
          nix.settings = inputs.aagl.nixConfig; # Set up Cachix

          programs = lib.listToAttrs (
            map (game: {
              name = game;
              value.enable = true;
            }) launchers # Adds launchers and /etc/hosts rules
          );
        }
      )
    ];

  meta.name = "aagl";
}
