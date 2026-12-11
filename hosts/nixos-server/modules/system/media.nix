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
  prowlarrPort = config.services.prowlarr.settings.server.port;
  sonarrConfig = "${config.services.sonarr.dataDir}/config.xml";
  sonarrApiKeyFile = "${config.services.sonarr.dataDir}/api.key";

  recyclarrCustomFormats = pkgs.writeTextDir "anime-time.json" (
    builtins.toJSON {
      trash_id = "a0000000000000000000000000000001";
      trash_scores.default = 3000;
      name = "Anime Time";
      includeCustomFormatWhenRenaming = false;
      specifications = [
        {
          name = "Anime Time";
          implementation = "ReleaseTitleSpecification";
          negate = false;
          required = true;
          fields.value = "\\bAnime[\\s._-]*Time\\b";
        }
      ];
    }
  );

  recyclarrSettings = (pkgs.formats.yaml { }).generate "settings.yml" {
    resource_providers = [
      {
        name = "local-anime-time";
        type = "custom-formats";
        service = "sonarr";
        path = "${recyclarrCustomFormats}";
      }
    ];
  };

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
    Session\GlobalMaxRatio=0
    Session\GlobalMaxSeedingMinutes=0
    Session\ShareLimitAction=Stop

    [LegalNotice]
    Accepted=true

    [AutoRun]
    enabled=true
    program=${jfdlFinish} "%K"

    [WebUI]
    Address=127.0.0.1
    LocalHostAuth=false
    ReverseProxySupportEnabled=false
  '';

  jfdlFinish = pkgs.writers.writePython3 "jfdl-finish" { } ''
    import json
    import os
    from pathlib import Path
    import re
    import sys
    import time
    import urllib.parse
    import urllib.request

    OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    QBT_URL = "http://127.0.0.1:${toString qbtPort}"
    DOWNLOADS_ROOT = Path(${builtins.toJSON downloadsDir}).resolve()
    TARGETS = {
        "jfdl-anime": Path(${builtins.toJSON animeDir}),
        "jfdl-tv": Path(${builtins.toJSON tvShowsDir}),
    }
    BRACKETS = re.compile(r"\[[^\]]*\]|【[^】]*】")
    EP_SEASON = re.compile(
        r"^(?P<show>.+?)(?:\s*[-–—]\s*|[.\s]+)"
        r"S(?P<season>\d{1,2})E\d{1,4}\b",
        re.IGNORECASE,
    )
    EP_NUMBER = re.compile(
        r"^(?P<show>.+?)\s*[-–—]\s*(?!19\d\d|20\d\d)\d{2,4}(?:\s|$|\(|v\d)",
        re.IGNORECASE,
    )


    def api(path, form=None):
        data = None
        headers = {}
        if form is not None:
            data = urllib.parse.urlencode(form).encode("utf-8")
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        req = urllib.request.Request(
            f"{QBT_URL}{path}",
            data=data,
            headers=headers,
            method="POST" if form is not None else "GET",
        )
        with OPENER.open(req, timeout=10) as resp:
            return resp.read().decode("utf-8")


    def strip_brackets(text):
        cleaned = BRACKETS.sub(" ", text)
        cleaned = re.sub(r"\s+", " ", cleaned).strip(" -_.")
        return cleaned or text


    def parse_episode(name):
        match = EP_SEASON.match(name)
        if match:
            show = match.group("show").replace(".", " ")
            show = re.sub(r"\s+", " ", show).strip(" -_.")
            if show:
                return show, f"Season {int(match.group('season')):02d}"
        match = EP_NUMBER.match(name)
        if match:
            show = re.sub(r"\s+", " ", match.group("show")).strip(" -_.")
            if show:
                return show, None
        return None, None


    def parse_override(raw_tags):
        for tag in raw_tags.split(","):
            tag = tag.strip()
            if tag.startswith("jfdl-name:"):
                name = urllib.parse.unquote(tag[10:]).strip()
                if Path(name).name == name and name not in ("", ".", ".."):
                    return name
        return None


    def remove_torrent(torrent_hash):
        api(
            "/api/v2/torrents/delete",
            {"hashes": torrent_hash, "deleteFiles": "false"},
        )
        query = urllib.parse.urlencode({"hashes": torrent_hash})
        deadline = time.monotonic() + 15.0
        while time.monotonic() < deadline:
            if not json.loads(api(f"/api/v2/torrents/info?{query}")):
                return
            time.sleep(0.25)


    def merge_dir(src, dest):
        conflicts = 0
        for root, dirs, files in os.walk(src):
            rel = Path(root).relative_to(src)
            target_dir = dest / rel
            target_dir.mkdir(parents=True, exist_ok=True)
            for name in files:
                s_file = Path(root) / name
                d_file = target_dir / name
                if d_file.exists():
                    print(
                        f"jfdl-finish: exists, skipping {d_file}",
                        file=sys.stderr,
                    )
                    conflicts += 1
                    continue
                os.rename(s_file, d_file)
        for root, dirs, files in os.walk(src, topdown=False):
            path = Path(root)
            try:
                path.rmdir()
            except OSError:
                pass
        return conflicts


    def prune_empty_parents(start):
        cur = start.resolve()
        while cur != DOWNLOADS_ROOT and DOWNLOADS_ROOT in cur.parents:
            try:
                cur.rmdir()
            except OSError:
                break
            cur = cur.parent


    def main():
        if len(sys.argv) < 2 or not sys.argv[1]:
            sys.exit(0)
        torrent_hash = sys.argv[1]
        query = urllib.parse.urlencode({"hashes": torrent_hash})
        items = json.loads(api(f"/api/v2/torrents/info?{query}"))
        if not items:
            sys.exit(0)
        info = items[0]
        dest_root = TARGETS.get(info.get("category", ""))
        if dest_root is None:
            sys.exit(0)

        src = Path(info["content_path"])
        override = parse_override(info.get("tags", ""))
        remove_torrent(torrent_hash)
        if not src.exists():
            print(f"jfdl-finish: missing {src}", file=sys.stderr)
            sys.exit(1)

        parent_before = src.parent
        if src.is_dir():
            clean_dir = strip_brackets(src.name)
            show, season = parse_episode(clean_dir)
            if show:
                target = dest_root / (override or show)
                if season:
                    target = target / season
                target.mkdir(parents=True, exist_ok=True)
                if merge_dir(src, target):
                    sys.exit(1)
            else:
                dest = dest_root / (override or clean_dir)
                if not dest.exists():
                    os.rename(src, dest)
                elif dest.is_dir():
                    if merge_dir(src, dest):
                        sys.exit(1)
                else:
                    print(f"jfdl-finish: collision at {dest}", file=sys.stderr)
                    sys.exit(1)
        else:
            clean_stem = strip_brackets(src.stem)
            clean_file = clean_stem + src.suffix
            show, season = parse_episode(clean_stem)
            if override or show:
                target = dest_root / (override or show)
                if season:
                    target = target / season
                target.mkdir(parents=True, exist_ok=True)
                dest = target / clean_file
            else:
                dest = dest_root / clean_file
            if dest.exists():
                print(f"jfdl-finish: exists {dest}", file=sys.stderr)
                sys.exit(1)
            os.rename(src, dest)
        prune_empty_parents(parent_before)


    if __name__ == "__main__":
        main()
  '';

  jfdlPkg = pkgs.writers.writePython3Bin "jfdl" { } ''
    import json
    import sys
    import urllib.parse
    import urllib.request
    import uuid
    from pathlib import Path

    OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    QBT_URL = "http://127.0.0.1:${toString qbtPort}"
    DOWNLOADS = ${builtins.toJSON downloadsDir}
    TARGETS = {
        "anime": ("jfdl-anime", ${builtins.toJSON animeDir}),
        "tv": ("jfdl-tv", ${builtins.toJSON tvShowsDir}),
    }


    def encode_multipart(fields):
        boundary = uuid.uuid4().hex
        chunks = []
        for key, value in fields:
            chunks.append(f"--{boundary}\r\n".encode("utf-8"))
            disp = f'Content-Disposition: form-data; name="{key}"\r\n\r\n'
            chunks.append(disp.encode("utf-8"))
            chunks.append(f"{value}\r\n".encode("utf-8"))
        chunks.append(f"--{boundary}--\r\n".encode("utf-8"))
        ctype = f"multipart/form-data; boundary={boundary}"
        return b"".join(chunks), ctype


    def main():
        if len(sys.argv) < 3 or len(sys.argv) > 4:
            print(
                "usage: jfdl <anime|tv> <magnet-or-url> [Show Name]",
                file=sys.stderr,
            )
            sys.exit(2)

        kind = sys.argv[1].lower()
        if kind not in TARGETS:
            print("target must be anime or tv", file=sys.stderr)
            sys.exit(2)

        url = sys.argv[2].strip()
        if not url:
            print("magnet/url must not be empty", file=sys.stderr)
            sys.exit(2)

        category, dest_dir = TARGETS[kind]
        fields = [
            ("urls", url),
            ("category", category),
            ("savepath", f"{DOWNLOADS}/{category}"),
            ("autoTMM", "false"),
            ("ratioLimit", "0"),
            ("seedingTimeLimit", "0"),
        ]
        override = None
        if len(sys.argv) == 4:
            override = sys.argv[3].strip()
            if Path(override).name != override or override in ("", ".", ".."):
                print("invalid show name override", file=sys.stderr)
                sys.exit(2)
            encoded = urllib.parse.quote(override, safe="")
            fields.append(("tags", f"jfdl-name:{encoded}"))

        body, ctype = encode_multipart(fields)
        req = urllib.request.Request(
            f"{QBT_URL}/api/v2/torrents/add",
            data=body,
            headers={"Content-Type": ctype},
            method="POST",
        )
        with OPENER.open(req, timeout=15) as resp:
            reply = resp.read().decode("utf-8").strip()
        ok = reply == "Ok."
        if not ok:
            try:
                data = json.loads(reply)
                ok = (
                    data.get("failure_count", 1) == 0
                    and (
                        data.get("success_count", 0) > 0
                        or data.get("pending_count", 0) > 0
                    )
                )
            except json.JSONDecodeError:
                ok = False
        if not ok:
            print(f"qBittorrent rejected torrent: {reply}", file=sys.stderr)
            sys.exit(1)

        target = f"{dest_dir}/{override}" if override else dest_dir
        print(f"Queued ({category}) -> {target}")


    if __name__ == "__main__":
        main()
  '';

  qbtConfPatch = pkgs.writers.writePython3 "qbittorrent-conf-patch" { } ''
    import os

    CONF = "${config.services.qbittorrent.profileDir}/qBittorrent/config/qBittorrent.conf"
    AUTORUN_PROG = (
        '${jfdlFinish} "%K"'
    )
    SECTIONS = {
        "BitTorrent": {
            "Session\\GlobalMaxRatio": "0",
            "Session\\GlobalMaxSeedingMinutes": "0",
            "Session\\ShareLimitAction": "Stop",
        },
        "AutoRun": {
            "enabled": "true",
            "program": AUTORUN_PROG,
        },
        "WebUI": {
            "Address": "127.0.0.1",
            "LocalHostAuth": "false",
            "ReverseProxySupportEnabled": "false",
        },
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
    seen = {name: set() for name in SECTIONS}
    present = set()
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if section in SECTIONS:
                for k, v in SECTIONS[section].items():
                    if k not in seen[section]:
                        out.append(f"{k}={v}")
            section = stripped[1:-1]
            if section in SECTIONS:
                present.add(section)
            out.append(line)
            continue
        key = line.split("=", 1)[0].strip() if "=" in line else ""
        if section == "WebUI" and key in DROP_WEBUI:
            continue
        if section in SECTIONS and key in SECTIONS[section]:
            out.append(f"{key}={SECTIONS[section][key]}")
            seen[section].add(key)
            continue
        if section == "Preferences" and key in DROP_PREFS:
            continue
        out.append(line)

    if section in SECTIONS:
        for k, v in SECTIONS[section].items():
            if k not in seen[section]:
                out.append(f"{k}={v}")
    for name, mapping in SECTIONS.items():
        if name not in present:
            if out and out[-1] != "":
                out.append("")
            out.append(f"[{name}]")
            for k, v in mapping.items():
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
    import os
    import sys
    import time
    import urllib.error
    import urllib.parse
    import urllib.request
    import xml.etree.ElementTree as ET

    OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    SONARR_CONFIG = ${builtins.toJSON sonarrConfig}
    SONARR_API_KEY = ${builtins.toJSON sonarrApiKeyFile}
    SONARR_URL = "http://127.0.0.1:${toString sonarrPort}/api/v3"
    QBT_URL = "http://127.0.0.1:${toString qbtPort}"
    PROWLARR_URL = "http://127.0.0.1:${toString prowlarrPort}/api/v1"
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
        with OPENER.open(req, timeout=45) as resp:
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
        tmp_key = f"{SONARR_API_KEY}.tmp"
        with open(tmp_key, "w", encoding="utf-8") as fh:
            fh.write(f"{api_key}\n")
        os.chmod(tmp_key, 0o600)
        os.replace(tmp_key, SONARR_API_KEY)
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
        return api_key


    def read_prowlarr_api_key():
        cred_dir = os.environ.get("CREDENTIALS_DIRECTORY", "")
        path = os.path.join(cred_dir, "prowlarr-env")
        with open(path, "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("PROWLARR__AUTH__APIKEY="):
                    key = line.split("=", 1)[1].strip()
                    if key:
                        return key
        raise RuntimeError("PROWLARR__AUTH__APIKEY missing")


    def wire_prowlarr(sonarr_api_key):
        api_key = read_prowlarr_api_key()
        headers = {"X-Api-Key": api_key}
        wait_until(
            "Prowlarr API",
            lambda: request(f"{PROWLARR_URL}/system/status", headers=headers),
        )

        _, apps = request(f"{PROWLARR_URL}/applications", headers=headers)
        has_sonarr = any(
            app.get("implementation") == "Sonarr" for app in (apps or [])
        )
        if not has_sonarr:
            _, schemas = request(
                f"{PROWLARR_URL}/applications/schema", headers=headers
            )
            app = next(
                (
                    s
                    for s in (schemas or [])
                    if s.get("implementation") == "Sonarr"
                ),
                None,
            )
            if app is None:
                raise RuntimeError("Sonarr schema missing from Prowlarr")
            overrides = {
                "prowlarrUrl": "http://127.0.0.1:${toString prowlarrPort}",
                "baseUrl": "http://127.0.0.1:${toString sonarrPort}",
                "apiKey": sonarr_api_key,
            }
            app["name"] = "Sonarr"
            app["syncLevel"] = "fullSync"
            for field in app.get("fields", []):
                if field.get("name") in overrides:
                    field["value"] = overrides[field["name"]]
            request(
                f"{PROWLARR_URL}/applications",
                method="POST",
                headers=headers,
                payload=app,
            )

        _, indexers = request(f"{PROWLARR_URL}/indexer", headers=headers)
        existing = indexers or []
        wanted = [
            {
                "name": "Nyaa.si",
                "definition": "nyaasi",
                "baseUrl": "https://nyaa.wiki/",
                "required": True,
            },
            {"name": "Knaben", "implementation": "knaben"},
            {"name": "The Pirate Bay", "definition": "thepiratebay"},
            {"name": "Tokyo Toshokan", "definition": "tokyotosho"},
        ]

        def matches(entry, spec):
            if "definition" in spec:
                val = (entry.get("definitionName") or "").lower()
                return val == spec["definition"]
            val = (entry.get("implementation") or "").lower()
            return val == spec["implementation"]

        missing = [
            spec
            for spec in wanted
            if not any(matches(idx, spec) for idx in existing)
        ]
        if missing:
            def load_schemas():
                _, schemas = request(
                    f"{PROWLARR_URL}/indexer/schema", headers=headers
                )
                items = schemas or []
                if any(
                    (s.get("definitionName") or "").lower() == "nyaasi"
                    for s in items
                ):
                    return items
                raise RuntimeError("Prowlarr Cardigann schemas not loaded yet")

            schemas = wait_until("Prowlarr indexer schemas", load_schemas)
            for spec in missing:
                tpl = next(
                    (s for s in schemas if matches(s, spec)),
                    None,
                )
                if tpl is None:
                    print(
                        f"media-wire: schema missing for {spec['name']}",
                        file=sys.stderr,
                    )
                    continue
                payload = json.loads(json.dumps(tpl))
                payload["name"] = spec["name"]
                payload["enable"] = True
                payload["appProfileId"] = 1
                payload["priority"] = 25
                if "baseUrl" in spec:
                    for field in payload.get("fields", []):
                        if field.get("name") == "baseUrl":
                            field["value"] = spec["baseUrl"]
                try:
                    request(
                        f"{PROWLARR_URL}/indexer",
                        method="POST",
                        headers=headers,
                        payload=payload,
                    )
                    print(f"media-wire: added indexer {spec['name']}")
                except (urllib.error.HTTPError, TimeoutError, OSError) as exc:
                    if spec.get("required"):
                        raise
                    print(
                        f"media-wire: skipped {spec['name']}: {exc}",
                        file=sys.stderr,
                    )

        sonarr_headers = {"X-Api-Key": sonarr_api_key}
        _, s_idx = request(
            f"{SONARR_URL}/indexer", headers=sonarr_headers
        )
        for idx in s_idx or []:
            if idx.get("implementation") == "Nyaa":
                request(
                    f"{SONARR_URL}/indexer/{idx['id']}",
                    method="DELETE",
                    headers=sonarr_headers,
                    parse_json=False,
                )

        request(
            f"{PROWLARR_URL}/command",
            method="POST",
            headers=headers,
            payload={"name": "ApplicationIndexerSync"},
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
        sonarr_api_key = wire_sonarr()
        wire_prowlarr(sonarr_api_key)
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
  environment.systemPackages = [ jfdlPkg ];

  systemd.tmpfiles.rules = [
    "d ${mediaRoot} 2775 root ${mediaGroup} -"
    "d ${downloadsDir} 2775 root ${mediaGroup} -"
    "d ${animeDir} 2775 root ${mediaGroup} -"
    "d ${tvShowsDir} 2775 root ${mediaGroup} -"
    "d /var/lib/recyclarr 0750 recyclarr recyclarr -"
    "L+ /var/lib/recyclarr/settings.yml - - - - ${recyclarrSettings}"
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

  services.prowlarr = {
    enable = true;
    openFirewall = false;
    environmentFiles = [ "${oidcDir}/prowlarr.env" ];
    settings = {
      server.bindaddress = "127.0.0.1";
      auth = {
        method = "External";
        required = "DisabledForLocalAddresses";
      };
    };
  };

  services.oauth2-proxy = {
    enable = true;
    provider = "oidc";
    oidcIssuerUrl = idUrl;
    clientID = "qbittorrent";
    clientSecretFile = "${oidcDir}/qbittorrent-secret";
    cookie = {
      secretFile = "${oidcDir}/oauth2-proxy-cookie-secret";
      domain = ".${domain}";
      secure = true;
    };
    httpAddress = "http://127.0.0.1:4180";
    redirectURL = "${qbtUrl}/oauth2/callback";
    upstream = [ "static://202" ];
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
      whitelist-domain = ".${domain}";
    };
  };

  services.recyclarr = {
    enable = true;
    configuration = {
      sonarr.main = {
        base_url = "http://127.0.0.1:${toString sonarrPort}";
        api_key._secret = sonarrApiKeyFile;
        delete_old_custom_formats = true;
        quality_definition.type = "series";
        quality_profiles = [
          {
            trash_id = "20e0fc959f1f1704bed501f23bdae76f";
            reset_unmatched_scores.enabled = true;
          }
          {
            trash_id = "c4cadd6b35b95f62c3d47a408e53e2f7";
            reset_unmatched_scores.enabled = true;
          }
        ];
        custom_format_groups.add = [
          {
            trash_id = "e3f37512790f00d0e89e54fe5e790d1c";
            assign_scores_to = [
              { trash_id = "c4cadd6b35b95f62c3d47a408e53e2f7"; }
            ];
          }
          {
            trash_id = "74aff4168620ed49dcc67e92b2c2a5b4";
            assign_scores_to = [
              { trash_id = "c4cadd6b35b95f62c3d47a408e53e2f7"; }
            ];
            exclude = [ "ae575f95ab639ba5d15f663bf019e3e8" ];
            select = [ "69aa1e159f97d860440b04cd6d590c4f" ];
          }
          {
            trash_id = "85fae4a2294965b75710ef2989c850eb";
            assign_scores_to = [
              { trash_id = "c4cadd6b35b95f62c3d47a408e53e2f7"; }
            ];
          }
          {
            trash_id = "59c3af66780d08332fdc64e68297098f";
            assign_scores_to = [
              { trash_id = "c4cadd6b35b95f62c3d47a408e53e2f7"; }
            ];
          }
        ];
        custom_formats = [
          {
            trash_ids = [ "a0000000000000000000000000000001" ];
            assign_scores_to = [
              {
                trash_id = "20e0fc959f1f1704bed501f23bdae76f";
                score = 3000;
              }
            ];
          }
          {
            trash_ids = [ "418f50b10f1907201b6cfdf881f467b7" ];
            assign_scores_to = [
              {
                trash_id = "20e0fc959f1f1704bed501f23bdae76f";
                score = 4000;
              }
            ];
          }
          {
            trash_ids = [ "9c14d194486c4014d422adc64092d794" ];
            assign_scores_to = [
              {
                trash_id = "20e0fc959f1f1704bed501f23bdae76f";
                score = 2500;
              }
            ];
          }
          {
            trash_ids = [ "e3515e519f3b1360cbfc17651944354c" ];
            assign_scores_to = [
              {
                trash_id = "20e0fc959f1f1704bed501f23bdae76f";
                score = 0;
              }
            ];
          }
        ];
        media_naming = {
          series = "jellyfin-tvdb";
          season = "default";
          episodes = {
            rename = true;
            standard = "default";
            daily = "default";
            anime = "default";
          };
        };
      };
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

  systemd.services.prowlarr = {
    wants = [
      "mihomo.service"
      "pocket-id-init.service"
    ];
    after = [
      "mihomo.service"
      "pocket-id-init.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
  };

  systemd.services.media-wire = {
    description = "Wire Sonarr, qBittorrent, and Jellyfin media libraries";
    wantedBy = [ "multi-user.target" ];
    wants = [
      "sonarr.service"
      "qbittorrent.service"
      "prowlarr.service"
      "jellyfin.service"
    ];
    after = [
      "sonarr.service"
      "qbittorrent.service"
      "prowlarr.service"
      "jellyfin.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      TimeoutStartSec = "120s";
      User = config.services.sonarr.user;
      Group = mediaGroup;
      LoadCredential = [ "prowlarr-env:${oidcDir}/prowlarr.env" ];
      ExecStart = mediaWireScript;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ReadWritePaths = [ config.services.sonarr.dataDir ];
    };
  };

  systemd.services.recyclarr = {
    wantedBy = [ "multi-user.target" ];
    wants = [
      "mihomo.service"
      "sonarr.service"
      "media-wire.service"
    ];
    after = [
      "mihomo.service"
      "sonarr.service"
      "media-wire.service"
    ];
    onFailure = [ "notify-failure@%n.service" ];
  };
}
