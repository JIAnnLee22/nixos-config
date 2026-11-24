{ inputs, pkgs, ... }:

{
  environment.systemPackages = [
    inputs.onmyoji.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
