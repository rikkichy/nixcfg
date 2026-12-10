{ config, lib, pkgs, ... }:

let
  domain = "kror.net";
  idUrl = "https://id.${domain}";
  jellyfinUrl = "https://jellyfin.${domain}";
  qbtHost = "qbt.${domain}";
  qbtUrl = "https://${qbtHost}";

  mediaGroup = "media";
  mediaRoot = "/srv/media";
  downloadsDir = "${mediaRoot}/downloads";
  animeDir = "${mediaRoot}/Anime";
  tvShowsDir = "${mediaRoot}/TVShows";
  oidcDir = "/var/lib/oidc";
  sonarrPort = config.services.sonarr.settings.server.port;
  qbtPort = config.services.qbittorrent.webuiPort;
  jellyfinPort = 8096;
  sonarrConfig = "${config.services.sonarr.dataDir}/config.xml";

  jellyfinOidcPlugin = pkgs.fetchzip {
    url = "https://github.com/aussierk/jellyfin-plugin-oidc/releases/download/v2.1.0.1/oidc-rbac.zip";
    stripRoot = false;
    hash = "sha256-EZ16RNEIzDgUCSH1GnDzYiWLUeHLhQyrhJygLXZjvTM=";
  };

  jellyfinOidcConfig = pkgs.writeText "Jellyfin.Plugin.OIDC.xml" ''
    <?xml version="1.0" encoding="utf-8"?>
    <PluginConfiguration xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
      <AutoCreateUsers>true</AutoCreateUsers>
      <ManageUserPolicy>true</ManageUserPolicy>
      <EnableLibraryAccessManagement>true</EnableLibraryAccessManagement>
      <ManageLoginButtonBranding>true</ManageLoginButtonBranding>
      <ServerBaseUrl>${jellyfinUrl}</ServerBaseUrl>
      <Providers>
        <OidcProviderConfig>
          <ProviderId>pocketid</ProviderId>
          <DisplayName>Pocket ID</DisplayName>
          <Authority>${idUrl}</Authority>
          <ClientId>jellyfin</ClientId>
          <ClientSecretFile>${oidcDir}/jellyfin-secret</ClientSecretFile>
          <Scopes>openid profile email groups</Scopes>
          <RoleClaim>groups</RoleClaim>
          <UsernameClaim>preferred_username</UsernameClaim>
          <AllowLoopbackAuthority>true</AllowLoopbackAuthority>
          <Enabled>true</Enabled>
        </OidcProviderConfig>
      </Providers>
      <RoleMappings>
        <RoleMapping>
          <RoleName>jellyfin-admin</RoleName>
          <IsAdmin>true</IsAdmin>
          <EnableAllLibraries>true</EnableAllLibraries>
          <EnableMediaPlayback>true</EnableMediaPlayback>
          <EnableRemoteAccess>true</EnableRemoteAccess>
          <EnableTranscoding>true</EnableTranscoding>
        </RoleMapping>
        <RoleMapping>
          <RoleName>jellyfin-users</RoleName>
          <IsAdmin>false</IsAdmin>
          <EnableAllLibraries>true</EnableAllLibraries>
          <EnableMediaPlayback>true</EnableMediaPlayback>
          <EnableRemoteAccess>true</EnableRemoteAccess>
          <EnableTranscoding>true</EnableTranscoding>
        </RoleMapping>
      </RoleMappings>
    </PluginConfiguration>
  '';

  jellyfinNetPatch = pkgs.writers.writePython3 "jellyfin-net-patch" { } ''
    import os
    import xml.etree.ElementTree as ET

    NET_XML = ${builtins.toJSON "${config.services.jellyfin.configDir}/network.xml"}
    XSI = "http://www.w3.org/2001/XMLSchema-instance"
    XSD = "http://www.w3.org/2001/XMLSchema"
    ET.register_namespace("xsi", XSI)
    ET.register_namespace("xsd", XSD)

    if os.path.exists(NET_XML):
        tree = ET.parse(NET_XML)
        root = tree.getroot()
    else:
        root = ET.Element("NetworkConfiguration")
        tree = ET.ElementTree(root)

    for tag in ("LocalNetworkAddresses", "KnownProxies"):
        elem = root.find(tag)
        if elem is None:
            elem = ET.SubElement(root, tag)
        elem.clear()
        item = ET.SubElement(elem, "string")
        item.text = "127.0.0.1"

    tmp = f"{NET_XML}.tmp"
    tree.write(tmp, encoding="utf-8", xml_declaration=True)
    os.chmod(tmp, 0o600)
    os.replace(tmp, NET_XML)
  '';

  jellyfinInitScript = pkgs.writeShellScript "jellyfin-oidc-plugin-init" ''
    set -eu
    pluginDir="${config.services.jellyfin.dataDir}/plugins/SSO-OIDC-Authentication_2.1.0.1"
    cfgDir="${config.services.jellyfin.dataDir}/plugins/configurations"
    cfgFile="$cfgDir/Jellyfin.Plugin.OIDC.xml"
    ${pkgs.coreutils}/bin/mkdir -p "$pluginDir" "$cfgDir" ${lib.escapeShellArg config.services.jellyfin.configDir}
    ${pkgs.coreutils}/bin/cp -rf --no-preserve=mode ${jellyfinOidcPlugin}/. "$pluginDir/"
    if [ ! -e "$cfgFile" ]; then
      ${pkgs.coreutils}/bin/install -Dm600 ${jellyfinOidcConfig} "$cfgFile"
    fi
    ${jellyfinNetPatch}
  '';

  qbtSeedConf = pkgs.writeText "qBittorrent.conf" ''
    [BitTorrent]
    Session\DefaultSavePath=${downloadsDir}
    Session\DisableAutoTMMByDefault=false
    Session\TempPathEnabled=false

    [LegalNotice]
    Accepted=true

    [WebUI]
    Address=127.0.0.1
    LocalHostAuth=false
    ReverseProxySupportEnabled=false
  '';

  qbtConfPatch = pkgs.writers.writePython3 "qbittorrent-conf-patch" { } ''
    import os

    CONF = "${config.services.qbittorrent.profileDir}/qBittorrent/config/qBittorrent.conf"
    WEBUI_KEYS = {
        "Address": "127.0.0.1",
        "LocalHostAuth": "false",
        "ReverseProxySupportEnabled": "false",
    }
    DROP_WEBUI = {"TrustedReverseProxiesList"}
    DROP_PREFS = {
        "WebUI\\Address",
        "WebUI\\LocalHostAuth",
        "WebUI\\ReverseProxySupportEnabled",
        "WebUI\\TrustedReverseProxiesList",
    }

    with open(CONF, "r", encoding="utf-8") as fh:
        lines = fh.read().splitlines()

    out = []
    section = None
    seen = set()
    has_webui = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if section == "WebUI":
                for k, v in WEBUI_KEYS.items():
                    if k not in seen:
                        out.append(f"{k}={v}")
            section = stripped[1:-1]
            if section == "WebUI":
                has_webui = True
            out.append(line)
            continue
        key = line.split("=", 1)[0].strip() if "=" in line else ""
        if section == "WebUI":
            if key in DROP_WEBUI:
                continue
            if key in WEBUI_KEYS:
                out.append(f"{key}={WEBUI_KEYS[key]}")
                seen.add(key)
                continue
        elif section == "Preferences" and key in DROP_PREFS:
            continue
        out.append(line)

    if section == "WebUI":
        for k, v in WEBUI_KEYS.items():
            if k not in seen:
                out.append(f"{k}={v}")
    if not has_webui:
        if out and out[-1] != "":
            out.append("")
        out.append("[WebUI]")
        for k, v in WEBUI_KEYS.items():
            out.append(f"{k}={v}")

    tmp = f"{CONF}.tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + "\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, CONF)
  '';

  qbtSeedScript = pkgs.writeShellScript "qbittorrent-seed-config" ''
    set -eu
    conf="${config.services.qbittorrent.profileDir}/qBittorrent/config/qBittorrent.conf"
    if [ ! -e "$conf" ]; then
      ${pkgs.coreutils}/bin/install -Dm600 ${qbtSeedConf} "$conf"
    fi
    ${qbtConfPatch}
  '';

  mediaWireScript = pkgs.writers.writePython3 "media-wire" { } ''
    import json
    import sys
    import time
    import urllib.error
    import urllib.parse
    import urllib.request
    import xml.etree.ElementTree as ET

    OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    SONARR_CONFIG = ${builtins.toJSON sonarrConfig}
    SONARR_URL = "http://127.0.0.1:${toString sonarrPort}/api/v3"
    QBT_URL = "http://127.0.0.1:${toString qbtPort}"
    JELLYFIN_URL = "http://127.0.0.1:${toString jellyfinPort}"
    LIBRARIES = [
        ("Anime", ${builtins.toJSON animeDir}),
        ("TVShows", ${builtins.toJSON tvShowsDir}),
    ]


    def request(url, method="GET", headers=None, payload=None, parse_json=True):
        data = None
        req_headers = dict(headers or {})
        if payload is not None:
            data = json.dumps(payload).encode("utf-8")
            req_headers.setdefault("Content-Type", "application/json")
        req = urllib.request.Request(
            url, data=data, headers=req_headers, method=method
        )
        with OPENER.open(req, timeout=10) as resp:
            body = resp.read().decode("utf-8")
            parsed = json.loads(body) if (body and parse_json) else body
            return resp.status, parsed


    def wait_until(desc, fn, timeout=60):
        deadline = time.monotonic() + timeout
        last_err = None
        while time.monotonic() < deadline:
            try:
                result = fn()
                if result is not None:
                    return result
            except Exception as exc:
                last_err = exc
            time.sleep(1)
        raise RuntimeError(f"timed out waiting for {desc}: {last_err}")


    def read_sonarr_api_key():
        tree = ET.parse(SONARR_CONFIG)
        key = tree.findtext("ApiKey")
        return key.strip() if key and key.strip() else None


    def wire_sonarr():
        api_key = wait_until("Sonarr config.xml", read_sonarr_api_key)
        headers = {"X-Api-Key": api_key}
        wait_until(
            "Sonarr API",
            lambda: request(f"{SONARR_URL}/system/status", headers=headers),
        )

        _, folders = request(f"{SONARR_URL}/rootfolder", headers=headers)
        existing = {entry["path"].rstrip("/") for entry in (folders or [])}
        for _, path in LIBRARIES:
            if path.rstrip("/") not in existing:
                request(
                    f"{SONARR_URL}/rootfolder",
                    method="POST",
                    headers=headers,
                    payload={"path": path},
                )

        _, clients = request(f"{SONARR_URL}/downloadclient", headers=headers)
        has_qbt = any(
            client.get("implementation") == "QBittorrent"
            for client in (clients or [])
        )
        if not has_qbt:
            wait_until(
                "qBittorrent API",
                lambda: request(
                    f"{QBT_URL}/api/v2/app/version", parse_json=False
                ),
            )
            _, schemas = request(
                f"{SONARR_URL}/downloadclient/schema", headers=headers
            )
            qbt = next(
                (
                    schema
                    for schema in (schemas or [])
                    if schema.get("implementation") == "QBittorrent"
                ),
                None,
            )
            if qbt is None:
                raise RuntimeError("QBittorrent schema missing from Sonarr")
            overrides = {
                "host": "127.0.0.1",
                "port": ${toString qbtPort},
                "useSsl": False,
                "tvCategory": "tv-sonarr",
            }
            qbt["name"] = "qBittorrent"
            qbt["enable"] = True
            qbt["priority"] = 1
            qbt["removeCompletedDownloads"] = True
            qbt["removeFailedDownloads"] = True
            for field in qbt.get("fields", []):
                if field.get("name") in overrides:
                    field["value"] = overrides[field["name"]]
            request(
                f"{SONARR_URL}/downloadclient",
                method="POST",
                headers=headers,
                payload=qbt,
            )


    def wire_jellyfin():
        _, info = wait_until(
            "Jellyfin API",
            lambda: request(f"{JELLYFIN_URL}/System/Info/Public"),
        )
        if info and info.get("StartupWizardCompleted"):
            return

        _, folders = request(f"{JELLYFIN_URL}/Library/VirtualFolders")
        existing = {entry.get("Name") for entry in (folders or [])}
        for name, path in LIBRARIES:
            if name not in existing:
                query = urllib.parse.urlencode(
                    {
                        "name": name,
                        "collectionType": "tvshows",
                        "paths": path,
                        "refreshLibrary": "false",
                    }
                )
                request(
                    f"{JELLYFIN_URL}/Library/VirtualFolders?{query}",
                    method="POST",
                    payload={
                        "LibraryOptions": {"EnableRealtimeMonitor": True}
                    },
                )


    def main():
        wire_sonarr()
        wire_jellyfin()


    if __name__ == "__main__":
        try:
            main()
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")
            print(f"HTTP {exc.code} on {exc.url}: {body}", file=sys.stderr)
            raise
  '';
in
{
  users.groups.${mediaGroup} = { };
  users.users.ri.extraGroups = [ mediaGroup ];

  systemd.tmpfiles.rules = [
    "d ${mediaRoot} 2775 root ${mediaGroup} -"
    "d ${downloadsDir} 2775 root ${mediaGroup} -"
    "d ${animeDir} 2775 root ${mediaGroup} -"
    "d ${tvShowsDir} 2775 root ${mediaGroup} -"
  ];

  services.jellyfin = {
    enable = true;
    group = mediaGroup;
    openFirewall = false;
  };

  services.sonarr = {
    enable = true;
    group = mediaGroup;
    openFirewall = false;
    environmentFiles = [ "${oidcDir}/sonarr.env" ];
    settings = {
      server.bindaddress = "127.0.0.1";
      auth = {
        oidcAuthority = idUrl;
        oidcClientId = "sonarr";
        oidcScopes = "openid profile email";
      };
    };
  };

  services.qbittorrent = {
    enable = true;
    group = mediaGroup;
    openFirewall = false;
    extraArgs = [ "--confirm-legal-notice" ];
  };

  services.oauth2-proxy = {
    enable = true;
    provider = "oidc";
    oidcIssuerUrl = idUrl;
    clientID = "qbittorrent";
    clientSecretFile = "${oidcDir}/qbittorrent-secret";
    cookie = {
      secretFile = "${oidcDir}/oauth2-proxy-cookie-secret";
      domain = qbtHost;
      secure = true;
    };
    httpAddress = "http://127.0.0.1:4180";
    redirectURL = "${qbtUrl}/oauth2/callback";
    upstream = [ "http://127.0.0.1:${toString qbtPort}" ];
    email.domains = [ "*" ];
    reverseProxy = true;
    trustedProxyIP = [ "127.0.0.1/32" ];
    passBasicAuth = false;
    passHostHeader = true;
    scope = "openid profile email";
    extraConfig = {
      code-challenge-method = "S256";
      insecure-oidc-allow-unverified-email = true;
      skip-provider-button = true;
    };
  };

  systemd.services.jellyfin = {
    wants = [ "oidc-provision.service" ];
    after = [
      "mihomo.service"
      "oidc-provision.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
    serviceConfig.ExecStartPre = [ jellyfinInitScript ];
  };

  systemd.services.sonarr = {
    wants = [ "oidc-provision.service" ];
    after = [
      "mihomo.service"
      "oidc-provision.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
    serviceConfig = {
      StateDirectoryMode = "0700";
      UMask = lib.mkForce "0002";
    };
  };

  systemd.services.qbittorrent = {
    after = [ "mihomo.service" ];
    onFailure = [ "notify-failure@%n.service" ];
    serviceConfig = {
      ExecStartPre = [ qbtSeedScript ];
      UMask = "0002";
    };
  };

  systemd.services.oauth2-proxy = {
    wants = [ "oidc-provision.service" ];
    after = [
      "mihomo.service"
      "oidc-provision.service"
      "traefik.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
    unitConfig.ConditionPathExists = "/etc/traefik/acme.env";
    serviceConfig.RestartSec = "5s";
  };

  systemd.services.media-wire = {
    description = "Wire Sonarr, qBittorrent, and Jellyfin media libraries";
    wantedBy = [ "multi-user.target" ];
    wants = [
      "sonarr.service"
      "qbittorrent.service"
      "jellyfin.service"
    ];
    after = [
      "sonarr.service"
      "qbittorrent.service"
      "jellyfin.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      TimeoutStartSec = "120s";
      User = config.services.sonarr.user;
      Group = mediaGroup;
      ExecStart = mediaWireScript;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  };
}
