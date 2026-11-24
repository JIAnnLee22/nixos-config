{ inputs ? null }:
[
  # Pi 固定上游发布版本 (1.5.2)
  (final: prev: {
    pi-coding-agent =
      if inputs != null && inputs ? pi then
        let
          piPackage = inputs.pi.packages.${prev.stdenv.hostPlatform.system}.default;
        in
        prev.symlinkJoin {
          name = "pi-coding-agent-${piPackage.version}";
          pname = "pi-coding-agent";
          inherit (piPackage) version;
          paths = [ piPackage ];
          nativeBuildInputs = [ prev.makeBinaryWrapper ];
          postBuild = ''
            wrapProgram $out/bin/pi \
              --set-default PI_SKIP_VERSION_CHECK 1 \
              --set-default PI_TELEMETRY 0
          '';
        }
      else
        prev.pi-coding-agent;
    pi = final.pi-coding-agent;
  })
]
