# ser 主机特定的网络配置（防火墙规则等）
{ ... }:

{
  # 跨境网络调优：本机作为发送端（上传）时使用 BBR，避免丢包导致 cwnd 崩溃；
  # tcp_notsent_lowat 限制未发送队列，降低上传时的排队延迟。
  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl = {
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.ipv4.tcp_notsent_lowat" = 131072;
  };

  networking.firewall = {
    enable = true;
    allowPing = true;
    allowedTCPPorts = [ 8848 12345 3389 ];
    allowedUDPPorts = [ 12345 ];
  };
}
