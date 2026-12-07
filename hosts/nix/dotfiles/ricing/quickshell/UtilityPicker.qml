pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "UtilityData.js" as UtilityData

Item {
    id: utility
    required property var host
    property var entries: []
    property string page: ""
    property string status: ""
    property int revision: 0
    property bool busy: false
    property var emojiEntries: []
    property string subscription: ""
    property string server: ""
    property string rawVpnOutput: ""
    property string currentTemp: ""
    readonly property string title: host.mode === "night-light" ? "Blue-light filter"
        : host.mode === "emoji" ? "Emoji"
        : page === "subscriptions" ? "VPN subscriptions" : page === "nodes" ? "VPN servers" : "VPN"
    signal resetSearch()

    function report(message) {
        host.errorMessage = host.errorMessage ? host.errorMessage + "\n" + message : message;
        console.warn(message);
    }

    function request(argv, done, requireOk, actionRequest, errorLabel) {
        const worker = utilityCommand.createObject(utility, {
            requestGeneration: host.generation,
            requestRevision: revision,
            callback: done,
            requireOk: !!requireOk,
            actionRequest: !!actionRequest,
            errorLabel: errorLabel || ""
        });
        worker.exec(argv);
    }

    function refreshNightLightEntries() {
        entries = [
            UtilityData.entry("Follow schedule", "boxicons-night-light-filled", "sun", ["reset"], "Auto", false),
            UtilityData.entry("Off", "boxicons-x-filled", "sun", ["identity", "true"], "6000 K", currentTemp === "6000"),
            UtilityData.entry("Warm", "boxicons-night-light-filled", "sun", ["temperature", "4000"], "4000 K", currentTemp === "4000"),
            UtilityData.entry("Warmer", "boxicons-night-light-filled", "sun", ["temperature", "3400"], "3400 K", currentTemp === "3400"),
            UtilityData.entry("Warmest", "boxicons-night-light-filled", "sun", ["temperature", "2700"], "2700 K", currentTemp === "2700")
        ];
    }

    function refreshVpnEntries() {
        if (!page) {
            entries = [
                UtilityData.entry("Switch subscription", "boxicons-shield-filled", "page", "subscriptions", subscription || "Select", false),
                UtilityData.entry("Choose server", "boxicons-swap-horizontal-filled", "page", "nodes", server || "Select", false),
                UtilityData.entry("Edit config", "boxicons-slider-filled", "edit", "", "nvim", false)
            ];
        } else if (rawVpnOutput) {
            entries = UtilityData.vpnRows(rawVpnOutput, page === "subscriptions", page === "subscriptions" ? subscription : server);
        }
    }

    function open(nextPage) {
        revision++;
        page = nextPage || "";
        busy = false;
        entries = [];
        status = "";
        rawVpnOutput = "";
        host.errorMessage = "";
        resetSearch();
        if (host.mode === "night-light") {
            currentTemp = "";
            refreshNightLightEntries();
            status = "Current temperature: loading…";
            request(["hyprctl", "hyprsunset", "temperature"], output => {
                if (!/^\d+$/.test(output.trim())) {
                    status = "Current temperature: unavailable";
                    report("Could not read the current temperature.");
                } else {
                    currentTemp = output.trim();
                    status = "Current temperature: " + currentTemp + " K";
                    refreshNightLightEntries();
                }
            }, false, false, "Could not read night-light temperature");
        } else if (host.mode === "emoji") {
            if (emojiEntries.length) {
                entries = emojiEntries;
            } else {
                status = "Loading emoji…";
                if (!Quickshell.env("QS_EMOJI_DATA")) {
                    report("QS_EMOJI_DATA is not configured.");
                    status = "";
                } else if (!emojiData.path) {
                    emojiData.path = Quickshell.env("QS_EMOJI_DATA");
                } else {
                    emojiData.reload();
                }
            }
        } else if (host.mode === "vpn") {
            subscription = "";
            server = "";
            status = "Loading VPN status…";
            if (!page)
                refreshVpnEntries();
            request(["vpn", "subscription"], output => {
                subscription = output.trim();
                updateVpnStatus();
                refreshVpnEntries();
            }, false, false, "Could not read VPN subscription");
            request(["vpn", "status"], output => {
                server = output.trim();
                updateVpnStatus();
                refreshVpnEntries();
            }, false, false, "Could not read VPN server");
            if (page) {
                request(["vpn", page === "subscriptions" ? "subscriptions" : "nodes"], output => {
                    rawVpnOutput = output;
                    refreshVpnEntries();
                }, false, false, page === "subscriptions" ? "Could not list VPN subscriptions" : "Could not list VPN servers");
            }
        }
    }

    function updateVpnStatus() {
        status = "Subscription: " + (subscription || "unavailable")
            + " · Server: " + (server || "unavailable");
    }

    function activate(entry) {
        if (busy)
            return;
        host.errorMessage = "";
        if (entry.action === "page") {
            open(entry.value);
            return;
        }
        busy = true;
        if (entry.action === "sun") {
            request(["hyprctl", "hyprsunset"].concat(entry.value), () => open(""), true, true, "Could not update blue-light filter");
        } else if (["subscription", "select"].includes(entry.action)) {
            request(["vpn", entry.action, entry.value], () => open(""), false, true, "Could not switch VPN");
        } else if (entry.action === "edit") {
            const path = Quickshell.env("QS_VPN_CONFIG");
            if (!path || !path.startsWith("/")) {
                busy = false;
                report("QS_VPN_CONFIG is not configured with an absolute path.");
                return;
            }
            request(["foot", "-e", "nvim", path], () => host.close(), false, true, "Could not open VPN config");
        } else if (entry.action === "emoji") {
            request(["wl-copy", "--", entry.value], () => host.close(), false, true, "Could not copy emoji");
        }
    }

    FileView {
        id: emojiData
        preload: true
        printErrors: false
        onLoaded: {
            try {
                utility.emojiEntries = UtilityData.emojis(text());
                if (utility.host.opened && utility.host.mode === "emoji") {
                    utility.entries = utility.emojiEntries;
                    utility.status = "";
                }
            } catch (error) {
                if (utility.host.opened && utility.host.mode === "emoji") {
                    utility.status = "";
                    utility.report(String(error));
                }
            }
        }
        onLoadFailed: error => {
            if (utility.host.opened && utility.host.mode === "emoji") {
                utility.status = "";
                utility.report("Could not load emoji data: " + error);
            }
        }
    }

    Component {
        id: utilityCommand
        Process {
            id: worker
            environment: Theme.externalProcessEnvironment
            property int requestGeneration: -1
            property int requestRevision: -1
            property var callback
            property bool requireOk: false
            property bool actionRequest: false
            property string errorLabel: ""
            property bool finished: false
            stdout: StdioCollector { id: output }
            stderr: StdioCollector { id: errors }
            function finish(code, status) {
                if (finished)
                    return;
                finished = true;
                failedStart.stop();
                if (UtilityData.current(utility.host.opened, utility.host.generation, requestGeneration, utility.revision, requestRevision)) {
                    if (UtilityData.succeeded(code, status, output.text, requireOk)) {
                        try {
                            callback(output.text);
                        } catch (error) {
                            if (actionRequest)
                                utility.busy = false;
                            utility.report(String(error));
                        }
                    } else {
                        if (actionRequest)
                            utility.busy = false;
                        utility.status = "";
                        const detail = errors.text.trim() || output.text.trim();
                        utility.report((errorLabel || "Action failed") + (detail ? ": " + detail : "."));
                    }
                }
                destroy();
            }
            onExited: (code, status) => finish(code, status)
            onRunningChanged: if (!running && !finished) failedStart.start()
            property Timer failureTimer: Timer {
                id: failedStart
                interval: 0
                onTriggered: worker.finish(-1, -1)
            }
        }
    }
}
