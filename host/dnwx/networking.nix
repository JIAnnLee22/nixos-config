# dnwx 主机特定的网络配置（防火墙规则等）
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

  # QEMU RDP (3389) 和 guide-image-service (8848) 由仓库外的配置启动。
  # RDP 不对局域网开放；图像服务允许从 eno1 进入的私有 IPv4 网段访问。
  networking.firewall = {
    enable = true;
    allowPing = true;
    extraCommands = ''
      for subnet in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16; do
        iptables -w -A nixos-fw -i eno1 -s "$subnet" -p tcp --dport 8848 -j nixos-fw-accept
      done
    '';
  };
}
