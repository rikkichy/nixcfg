const blockedHosts = new Set(`
ifconfig.me ifconfig.co ifconfig.io ifconfig.pro icanhazip.com ipinfo.io ipinfo.app
ipify.org api.ipify.org api64.ipify.org ipv4.icanhazip.com ipv6.icanhazip.com
checkip.amazonaws.com checkip.dyndns.org ipecho.net ident.me v4.ident.me v6.ident.me
ip.sb api.ip.sb ip.seeip.org seeip.org myexternalip.com wgetip.com ip4.me ip6.me
whatismyip.akamai.com whatismyipaddress.com whatismyip.com ip-api.com ipapi.co
ipapi.is ipwho.is ipgeolocation.io ipdata.co ipregistry.co iplocation.net ipchicken.com
curlmyip.net curlmyip.org curlmyip.com eth0.me eth0.me.uk ip.tyk.nu ipv4.wtfismyip.com
wtfismyip.com ipv4bot.whatismyipaddress.com diagnostic.opendns.com resolver1.opendns.com
ns1.google.com myip.opendns.com o-o.myaddr.l.google.com whoami.akamai.net whoami.cloudflare
`.trim().split(/\s+/));

const ipReason = "You're strictly forbidden to discover, retrieve, infer, or disclose this machine's public IP address. Do not use curl, wget, DNS queries, external APIs, websites, or any other method to determine it, directly or indirectly.";
const vpnReason = "You're strictly forbidden to change VPN state at runtime. Use `vpn status`, `vpn list`, `vpn groups`, or `vpn doctor` for read-only inspection. If a change is needed, ask the operator to make it. Do not bypass this restriction with another tool.";
const vpnReadOnly = new Set(["", "status", "list", "nodes", "groups", "doctor", "subscription", "subscriptions", "-h", "--help"]);
const httpTools = new Set(["curl", "wget"]);
const dnsTools = new Set(["dig", "drill", "host", "nslookup"]);
const wrapperWithArg: Record<string, Set<string>> = {
  env: new Set(["-u", "--unset", "-C", "--chdir", "-S", "--split-string"]),
  nice: new Set(["-n", "--adjustment"]),
  sudo: new Set(["-u", "-g", "-C", "-D", "-h", "-p", "-r", "-t", "-T", "-U"]),
  timeout: new Set(["-k", "--kill-after", "-s", "--signal"]),
};

export function checkPublicIpOrVpn(command: string): string | null {
  let executable: string | undefined;
  let wrapper: string | undefined;
  let skipNext = false;
  let needDuration = false;
  let vpnAction: string | undefined;
  let vpnSkipGroup = false;
  for (const [raw] of command.matchAll(/(?:[^\s;&|()'"\\]+|'[^']*'|"(?:\\.|[^"\\])*"|\\[\s\S])+|[;&|()\n]/g)) {
    if (/^[;&|()\n]$/.test(raw)) {
      executable = undefined;
      wrapper = undefined;
      skipNext = false;
      needDuration = false;
      vpnAction = undefined;
      vpnSkipGroup = false;
      continue;
    }
    const word = raw.replace(/\\\n/g, "").replace(/\\(.)|['"]/gs, (_, escaped) => escaped ?? "");
    if (!executable) {
      if (!word) continue;
      if (skipNext) {
        skipNext = false;
        continue;
      }
      if (word === "--") {
        wrapper = undefined;
        continue;
      }
      if (wrapper && word.startsWith("-")) {
        if (wrapperWithArg[wrapper]?.has(word)) skipNext = true;
        continue;
      }
      if (needDuration) {
        needDuration = false;
        wrapper = undefined;
        continue;
      }
      if (wrapper === "env" && /^[a-zA-Z_]\w*=/.test(word)) continue;
      wrapper = undefined;
      if (/^[a-zA-Z_]\w*=/.test(word)) continue;
      const base = word.split("/").pop() ?? "";
      if (/^(?:command|exec|nohup|time)$/.test(base)) {
        wrapper = base;
        continue;
      }
      if (base in wrapperWithArg) {
        wrapper = base;
        needDuration = base === "timeout";
        continue;
      }
      executable = base;
    } else if (executable === "vpn") {
      if (vpnAction === undefined) {
        if (vpnSkipGroup) {
          vpnSkipGroup = false;
          continue;
        }
        if (word === "-g" || word === "--group") {
          vpnSkipGroup = true;
          continue;
        }
        if (word.startsWith("--group=") || word === "--") continue;
        vpnAction = word;
        if (word === "ip") return ipReason;
        if (!vpnReadOnly.has(word)) return vpnReason;
      } else if (vpnAction === "subscription" && word) {
        return vpnReason;
      }
    } else if (httpTools.has(executable)) {
      const target = word.replace(/^--url=/, "");
      if (!target || /^[-/]/.test(target)) continue;
      const url = URL.parse(/^[a-z][a-z\d+.-]*:\/\//i.test(target) ? target : `http://${target}`);
      if (url && blockedHosts.has(url.hostname.toLowerCase().replace(/\.$/, ""))) return ipReason;
    } else if (dnsTools.has(executable)) {
      if (!word || /^[-+]/.test(word)) continue;
      const host = word.replace(/^@/, "").toLowerCase().replace(/\.$/, "");
      if (blockedHosts.has(host)) return ipReason;
    }
  }
  return null;
}

if (import.meta.main) {
  const raw = await new Response(Bun.stdin).text();
  let payload: Record<string, unknown> = {};
  try {
    payload = raw.trim() ? JSON.parse(raw) as Record<string, unknown> : {};
  } catch {
    process.stdout.write('{"decision":"allow"}\n');
    process.exit(0);
  }
  const toolCall = (payload.toolCall && typeof payload.toolCall === "object")
    ? payload.toolCall as Record<string, unknown>
    : {};
  const args = (toolCall.args && typeof toolCall.args === "object")
    ? toolCall.args as Record<string, unknown>
    : {};
  const command = typeof args.CommandLine === "string"
    ? args.CommandLine
    : typeof args.command === "string"
      ? args.command
      : "";
  const reason = command ? checkPublicIpOrVpn(command) : null;
  process.stdout.write(`${JSON.stringify(reason ? { decision: "deny", reason } : { decision: "allow" })}\n`);
}
