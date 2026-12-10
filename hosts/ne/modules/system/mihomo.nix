{ config, lib, pkgs, ... }:
let
  renderer = pkgs.callPackage ../../../../common/pkgs/mihomo-config { };
  template = pkgs.callPackage ../../../../common/pkgs/mihomo-template.nix {
    mihomo-config = renderer;
  };
  dnsWrapperSrc = pkgs.writeText "mihomo-darwin-dns.c" ''
    #include <CoreFoundation/CoreFoundation.h>
    #include <SystemConfiguration/SystemConfiguration.h>
    #include <errno.h>
    #include <ifaddrs.h>
    #include <netinet/in.h>
    #include <signal.h>
    #include <stdbool.h>
    #include <stdint.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <sys/socket.h>
    #include <sys/wait.h>
    #include <unistd.h>

    static volatile sig_atomic_t child_pid = -1;

    static void forward_signal(int sig) {
      pid_t pid = (pid_t)child_pid;
      if (pid > 0) {
        kill(pid, sig);
      }
    }

    static bool has_utun_ipv4(const char *iface) {
      struct ifaddrs *ifap = NULL;
      if (getifaddrs(&ifap) != 0) {
        return false;
      }
      bool found = false;
      for (struct ifaddrs *ifa = ifap; ifa != NULL; ifa = ifa->ifa_next) {
        if (ifa->ifa_name != NULL && ifa->ifa_addr != NULL &&
            ifa->ifa_addr->sa_family == AF_INET &&
            strcmp(ifa->ifa_name, iface) == 0) {
          found = true;
          break;
        }
      }
      freeifaddrs(ifap);
      return found;
    }

    static SCDynamicStoreRef register_dns(void) {
      SCDynamicStoreRef store =
          SCDynamicStoreCreate(NULL, CFSTR("org.nixos.mihomo"), NULL, NULL);
      if (store == NULL) {
        return NULL;
      }
      CFStringRef key = CFSTR("State:/Network/Service/org.nixos.mihomo/DNS");
      CFStringRef server = CFSTR("198.18.0.2");
      CFStringRef match_all = CFSTR("");
      int32_t order_val = 1;
      int32_t no_search_val = 1;
      CFNumberRef order = CFNumberCreate(NULL, kCFNumberSInt32Type, &order_val);
      CFNumberRef no_search =
          CFNumberCreate(NULL, kCFNumberSInt32Type, &no_search_val);
      CFArrayRef servers = CFArrayCreate(
          NULL, (const void **)&server, 1, &kCFTypeArrayCallBacks);
      CFArrayRef domains = CFArrayCreate(
          NULL, (const void **)&match_all, 1, &kCFTypeArrayCallBacks);
      CFArrayRef orders = CFArrayCreate(
          NULL, (const void **)&order, 1, &kCFTypeArrayCallBacks);
      const void *keys[4] = {
          CFSTR("ServerAddresses"),
          CFSTR("SupplementalMatchDomains"),
          CFSTR("SupplementalMatchOrders"),
          CFSTR("SupplementalMatchDomainsNoSearch"),
      };
      const void *vals[4] = {servers, domains, orders, no_search};
      CFDictionaryRef dict = CFDictionaryCreate(
          NULL, keys, vals, 4, &kCFTypeDictionaryKeyCallBacks,
          &kCFTypeDictionaryValueCallBacks);
      bool ok = false;
      if (dict != NULL) {
        SCDynamicStoreRemoveValue(store, key);
        ok = SCDynamicStoreAddTemporaryValue(store, key, dict);
        CFRelease(dict);
      }
      if (orders != NULL) CFRelease(orders);
      if (domains != NULL) CFRelease(domains);
      if (servers != NULL) CFRelease(servers);
      if (no_search != NULL) CFRelease(no_search);
      if (order != NULL) CFRelease(order);
      if (!ok) {
        CFRelease(store);
        return NULL;
      }
      return store;
    }

    int main(int argc, char **argv) {
      if (argc < 2) {
        fprintf(stderr, "usage: mihomo-darwin-dns <command> [args...]\n");
        return 2;
      }
      struct sigaction sa;
      memset(&sa, 0, sizeof(sa));
      sa.sa_handler = forward_signal;
      sigaction(SIGTERM, &sa, NULL);
      sigaction(SIGINT, &sa, NULL);
      sigaction(SIGHUP, &sa, NULL);

      pid_t pid = fork();
      if (pid < 0) {
        perror("fork");
        return 1;
      }
      if (pid == 0) {
        execv(argv[1], &argv[1]);
        perror("execv");
        _exit(127);
      }
      child_pid = pid;

      int status = 0;
      bool tun_ready = false;
      for (int i = 0; i < 50; i++) {
        pid_t done = waitpid(pid, &status, WNOHANG);
        if (done == pid) {
          return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
        }
        if (has_utun_ipv4("utun198")) {
          tun_ready = true;
          break;
        }
        usleep(100000);
      }

      SCDynamicStoreRef store = NULL;
      if (tun_ready) {
        store = register_dns();
        if (store == NULL) {
          fprintf(stderr, "mihomo-darwin-dns: failed to register temporary DNS\n");
        }
      } else {
        fprintf(stderr, "mihomo-darwin-dns: utun198 did not come up; skipping DNS registration\n");
      }

      while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
          break;
        }
      }

      if (store != NULL) {
        SCDynamicStoreRemoveValue(
            store, CFSTR("State:/Network/Service/org.nixos.mihomo/DNS"));
        CFRelease(store);
      }
      return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
    }
  '';
  dnsWrapper = pkgs.runCommand "mihomo-darwin-dns" {
    nativeBuildInputs = [ pkgs.stdenv.cc ];
  } ''
    mkdir -p "$out/bin"
    "$CC" -O2 -Wall -Wextra -Werror \
      ${dnsWrapperSrc} \
      -framework CoreFoundation -framework SystemConfiguration \
      -o "$out/bin/mihomo-darwin-dns"
  '';
  startScript = pkgs.writeShellScript "mihomo-start" ''
    set -eu
    umask 077
    ${pkgs.coreutils}/bin/install -d -m 0700 /var/run/mihomo /var/db/mihomo
    ${lib.getExe renderer} \
      ${lib.escapeShellArg config.networking.hostName} \
      ${template} \
      /etc/mihomo/subscription.url \
      /etc/mihomo/quattro.url \
      /var/run/mihomo/config.yaml \
      /var/run/mihomo-api.header \
      ${lib.escapeShellArg config.system.primaryUser}
    exec ${dnsWrapper}/bin/mihomo-darwin-dns \
      ${lib.getExe pkgs.mihomo} -d /var/db/mihomo -f /var/run/mihomo/config.yaml
  '';
  reloadScript = pkgs.writeShellScript "mihomo-reload-check" ''
    set -eu
    umask 077
    [ -f /etc/mihomo/subscription.url ] && [ -f /etc/mihomo/quattro.url ] || exit 0
    dir=$(${pkgs.coreutils}/bin/mktemp -d /var/run/mihomo-check.XXXXXX)
    trap '${pkgs.coreutils}/bin/rm -rf -- "$dir"' EXIT
    ${pkgs.coreutils}/bin/mkdir -p "$dir/providers"
    printf 'proxies: []\n' > "$dir/providers/primary.yaml"
    printf 'proxies: []\n' > "$dir/providers/quattro.yaml"
    ${lib.getExe renderer} --dry-run \
      ${lib.escapeShellArg config.networking.hostName} \
      ${template} \
      /etc/mihomo/subscription.url \
      /etc/mihomo/quattro.url \
      "$dir/config.yaml"
    HOME="$dir" ${lib.getExe pkgs.mihomo} -t -d "$dir" -f "$dir/config.yaml"
    exec /bin/launchctl kickstart -k system/org.nixos.mihomo
  '';
  refreshScript = pkgs.writeShellScript "mihomo-refresh" ''
    set -eu
    api=http://127.0.0.1:9090
    hdr=/var/run/mihomo-api.header
    [ -r "$hdr" ] || exit 0
    /bin/launchctl print system/org.nixos.mihomo 2>/dev/null \
      | ${pkgs.gnugrep}/bin/grep -Eq '^[[:space:]]*state = running$' || exit 0
    ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 5 -X DELETE "$api/connections"
    failed=0
    for provider in primary quattro; do
      ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 15 -X PUT "$api/providers/proxies/$provider" || failed=1
      ${lib.getExe pkgs.curl} -fsS --noproxy '*' --header "@$hdr" --max-time 15 "$api/providers/proxies/$provider/healthcheck" || failed=1
    done
    exit "$failed"
  '';
  waitForStore = script: [
    "/bin/sh"
    "-c"
    "/bin/wait4path ${script} && exec ${script}"
  ];
in
{
  environment.systemPackages = [ (pkgs.callPackage ../../../../common/pkgs/vpn.nix { }) ];

  launchd.daemons.mihomo.serviceConfig = {
    ProgramArguments = waitForStore startScript;
    RunAtLoad = true;
    KeepAlive.PathState."/etc/mihomo/subscription.url" = true;
    ThrottleInterval = 5;
    StandardOutPath = "/var/log/mihomo.log";
    StandardErrorPath = "/var/log/mihomo.log";
  };

  launchd.daemons.mihomo-reload.serviceConfig = {
    ProgramArguments = waitForStore reloadScript;
    WatchPaths = [
      "/etc/mihomo/subscription.url"
      "/etc/mihomo/quattro.url"
    ];
    ThrottleInterval = 5;
    StandardOutPath = "/var/log/mihomo-reload.log";
    StandardErrorPath = "/var/log/mihomo-reload.log";
  };

  launchd.daemons.mihomo-refresh.serviceConfig = {
    ProgramArguments = waitForStore refreshScript;
    WatchPaths = [ "/var/run/resolv.conf" ];
    ThrottleInterval = 5;
    StandardOutPath = "/var/log/mihomo-refresh.log";
    StandardErrorPath = "/var/log/mihomo-refresh.log";
  };
}
