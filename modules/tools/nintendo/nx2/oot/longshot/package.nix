{
  appimageTools,
  buildFHSEnv,
  fetchurl,
  installDesktopEntry,
  lib,
  makeDesktopItem,
  makeWrapper,
  runCommand,
  stdenvNoCC,
}:

let
  source = builtins.fromJSON (builtins.readFile ./source.json);
  launcher = builtins.fromJSON (builtins.readFile ./launcher.json);
  pname = "longshot";
  inherit (source) version;
  desktopFile = "longshot-launcher.desktop";

  noCache = _: {
    icedosNoCache = true;
    preferLocalBuild = true;
    allowSubstitutes = false;
  };

  # The builder reads its tools from its own file, so it runs as a copy, not via ld.so.
  builder =
    (runCommand "longshot-builder-${version}" { } ''
      install -Dm755 ${fetchurl { inherit (source) url hash; }} $out/bin/longshot-builder
    '').overrideAttrs
      noCache;

  launcherContents =
    (appimageTools.extract {
      pname = "longshot-launcher";
      inherit (launcher) version;
      src = fetchurl { inherit (launcher) url hash; };
    }).overrideAttrs
      noCache;

  fhs = buildFHSEnv (
    appimageTools.defaultFhsEnvArgs
    // {
      pname = "longshot-fhs";
      inherit version;
      runScript = "env";
      # The builder dlopens these by name: SDL3 for controllers, libdecor for Wayland window frames.
      targetPkgs =
        pkgs:
        (appimageTools.defaultFhsEnvArgs.targetPkgs pkgs)
        ++ [
          pkgs.sdl3
          pkgs.libdecor
        ];
    }
  );

  desktopItem = makeDesktopItem {
    name = "longshot-launcher";
    desktopName = "Longshot Launcher";
    comment = "Builds Ocarina of Time for PC from your own copy of the game";
    exec = "/@out@/bin/longshot-launcher";
    icon = "longshot";
    type = "Application";
    categories = [ "Game" ];
    startupWMClass = "longshot-launcher";

    actions.Play = {
      name = "Play";
      exec = "/@out@/bin/longshot play";
    };
  };
in
stdenvNoCC.mkDerivation {
  inherit pname version;

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  # A built game folder records LONGSHOT_BUILDER_EXE to find its builder, so point it off the store.
  # Run alone, the builder keeps its profile and game folder beside itself: move them out of the store.
  # The builder's unpacked tools have no CA path of their own, so their downloads need SSL_CERT_FILE.
  # The launcher fetches and unpacks its own builder versions, which then run in the same FHS env.
  installPhase = ''
    runHook preInstall

    makeWrapper ${fhs}/bin/longshot-fhs $out/bin/longshot \
      --add-flags ${builder}/bin/longshot-builder \
      --run 'data="''${XDG_DATA_HOME:-$HOME/.local/share}/longshot-builder"' \
      --run 'export LONGSHOT_PROFILE_DIR="''${LONGSHOT_PROFILE_DIR:-$data/profile}"' \
      --run 'export LONGSHOT_BUILDS_DIR="''${LONGSHOT_BUILDS_DIR:-$data/builds}"' \
      --set-default LONGSHOT_BUILDER_EXE /run/current-system/sw/bin/longshot \
      --set-default SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt

    makeWrapper ${fhs}/bin/longshot-fhs $out/bin/longshot-launcher \
      --add-flags ${launcherContents}/AppRun \
      --set-default SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt

    install -Dm644 ${launcherContents}/longshot-launcher.png $out/share/pixmaps/longshot.png

    ${installDesktopEntry { inherit desktopItem desktopFile; }}

    runHook postInstall
  '';

  meta = {
    description = "Native PC recompilation of Ocarina of Time for Switch 2, built from your own copy";
    homepage = "https://longshot.magicbean.dev/";
    license = lib.licenses.gpl3Plus;
    mainProgram = pname;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
