{ inputs, pkgs, ... }:
let
  # Pin an official standalone build; retain the input's NixOS/JBR packaging.
  kotlin_lsp = inputs.kotlin_lsp.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
    version = "271.2085.0";
    src = pkgs.fetchurl {
      url = "https://download.jetbrains.com/language-server/kotlin-server/271.2085.0/kotlin-server-271.2085.0.tar.gz";
      hash = "sha256-45jnmQJ/QXSeoz+qV0cDB9E9QPkQlhhYx+MK29d4rgg=";
    };
    postInstall = (old.postInstall or "") + ''
      test -x "$out/bin/intellij-server"
      ln -sfn "$out/bin/intellij-server" "$out/bin/kotlin-lsp"
    '';
  });
in
{
  home.packages = with pkgs; [
    clang-tools
    lua-language-server
    kotlin_lsp
    jdt-language-server
    groovy-language-server
    lemminx
    nil
    # Nix wraps rust-analyzer with the matching rustPlatform.rustLibSrc.
    rust-analyzer
    rustc
    cargo
    rustfmt
    gcc
  ];
}
