{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  runtimeShell,
  jdk25,
  coreutils,
  curl,
  findutils,
  gawk,
  glibc,
  gnused,
  gnutar,
  gzip,
  util-linux,
}:

let
  baseUrl = "https://packages.jetbrains.team/maven/p/amper/amper/org/jetbrains/kotlin/kotlin-cli";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "kotlin-toolchain";
  version = "0.15.0";

  # The upstream installer pins the wrapper, which in turn pins the distribution.
  src = fetchurl {
    url = "${baseUrl}/${finalAttrs.version}/kotlin-cli-${finalAttrs.version}-dist.tgz";
    hash = "sha256-sbvT+klXcdTA8fNa1F0kV++95osLTa2qmM+HkNtF4/A=";
  };
  wrapper = fetchurl {
    url = "${baseUrl}/${finalAttrs.version}/kotlin-cli-${finalAttrs.version}-wrapper";
    hash = "sha256-uZZHo5V40gupMsxT0ZUj7go5i7kzPw+qSQbAD7WO8TY=";
  };

  sourceRoot = ".";
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    dist="$out/libexec/kotlin-toolchain"
    mkdir -p "$dist"
    cp -r bin extra lib licenses third-party-sources NOTICE.txt kotlin-cli.args "$dist/"
    install -m755 "$wrapper" "$dist/kotlin"
    patchShebangs --host "$dist/kotlin"

    # Use the store for the packaged version; keep upstream provisioning for other project pins.
    substituteInPlace "$dist/kotlin" \
      --replace-fail '
    download_and_extract "Kotlin Toolchain distribution v$kotlin_cli_version" "$kotlin_cli_url" "$kotlin_cli_sha256" 256 "$kotlin_cli_cache_dir" "$kotlin_cli_target_dir" "true"
    ' "
    if [ \"\$kotlin_cli_version\" = '${finalAttrs.version}' ] && [ \"\$kotlin_cli_sha256\" = 'b1bbd3fa495771d4c0f1f35ad45d2457efbde68b0b4dadaa98cf8790db45e3f0' ]; then
      kotlin_cli_target_dir='$dist'
    else
      download_and_extract \"Kotlin Toolchain distribution v\$kotlin_cli_version\" \"\$kotlin_cli_url\" \"\$kotlin_cli_sha256\" 256 \"\$kotlin_cli_cache_dir\" \"\$kotlin_cli_target_dir\" true
    fi
    " \
      --replace-fail 'exec /bin/sh "$launcher_script" "$@"' 'exec ${runtimeShell} "$launcher_script" "$@"'

    makeWrapper "$dist/kotlin" "$out/bin/kotlin" \
      --set-default KOTLIN_CLI_JAVA_HOME "${jdk25.home}" \
      --prefix PATH : "${
        lib.makeBinPath [
          coreutils
          curl
          findutils
          gawk
          glibc.bin
          gnused
          gnutar
          gzip
          util-linux
        ]
      }"

    runHook postInstall
  '';

  meta = {
    description = "JetBrains Kotlin Toolchain CLI for JVM and multiplatform projects";
    homepage = "https://kotlin-toolchain.org/";
    license = lib.licenses.asl20;
    mainProgram = "kotlin";
    platforms = lib.platforms.linux;
  };
})
