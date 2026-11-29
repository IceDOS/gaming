{
  appimageTools,
  buildFHSEnv,
  fetchurl,
  installDesktopEntry,
  lib,
  makeDesktopItem,
  makeWrapper,
  stdenvNoCC,
}:

let
  source = builtins.fromJSON (builtins.readFile ./source.json);
  launcher = builtins.fromJSON (builtins.readFile ./launcher.json);
  pname = "longshot";
  inherit (source) version;
  desktopFile = "longshot-launcher.desktop";

  extract =
    pname: pin:
    (appimageTools.extract {
      inherit pname;
      inherit (pin) version;
      src = fetchurl { inherit (pin) url hash; };
    }).overrideAttrs
      (_: {
        icedosNoCache = true;
        preferLocalBuild = true;
        allowSubstitutes = false;
      });

  contents = extract pname source;
  launcherContents = extract "longshot-launcher" launcher;

  fhs = buildFHSEnv (
    appimageTools.defaultFhsEnvArgs
    // {
      pname = "longshot-fhs";
      inherit version;
      runScript = "env";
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
      exec = "/@out@/bin/longshot --play";
    };
  };
in
stdenvNoCC.mkDerivation {
  inherit pname version;

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  # APPIMAGE becomes LONGSHOT_BUILDER_EXE, which a built game folder records to find its builder.
  # The bundled Python has no CA path of its own, so its tool downloads need SSL_CERT_FILE.
  # The launcher fetches and unpacks its own builder versions, which then run in the same FHS env.
  installPhase = ''
    runHook preInstall

    makeWrapper ${fhs}/bin/longshot-fhs $out/bin/longshot \
      --add-flags ${contents}/AppRun \
      --set-default APPIMAGE /run/current-system/sw/bin/longshot \
      --set-default SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt

    makeWrapper ${fhs}/bin/longshot-fhs $out/bin/longshot-launcher \
      --add-flags ${launcherContents}/AppRun \
      --set-default SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt

    install -Dm644 ${contents}/longshot.png $out/share/pixmaps/longshot.png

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
