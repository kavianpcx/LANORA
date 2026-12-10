#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::{io::Write, path::PathBuf, process::Stdio};
use tauri::{Manager, State};
use tokio::sync::Mutex;

struct Engine {
    child: Mutex<Option<tokio::process::Child>>,
    config: Mutex<Option<PathBuf>>,
    rpc_port: Mutex<u16>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct EngineConfig {
    network_name: String,
    network_secret: String,
    peer_url: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct EngineStatus {
    running: bool,
    virtual_ip: Option<String>,
    state: &'static str,
    error: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    virtual_ip_issue: Option<VirtualIpIssue>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
enum VirtualIpIssue {
    RpcTimeout,
    RpcFailed,
    RpcMalformed,
    IpMissing,
}

#[derive(Serialize, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
struct PeerStatus {
    virtual_ip: String,
    latency_ms: Option<f64>,
    route_type: Option<&'static str>,
}

fn collect_peer_statuses(value: &Value, output: &mut Vec<PeerStatus>) {
    match value {
        Value::Array(items) => {
            for item in items {
                collect_peer_statuses(item, output);
            }
        }
        Value::Object(fields) => {
            let cost = fields.get("cost").and_then(Value::as_str);
            // Only a known active route demonstrates peer reachability.
            if matches!(cost, Some("Direct" | "Relay")) {
                let raw_ip = fields
                    .get("ipv4")
                    .or_else(|| fields.get("cidr"))
                    .and_then(Value::as_str)
                    .unwrap_or_default()
                    .split('/')
                    .next()
                    .unwrap_or_default();
                if let Ok(ip) = raw_ip.parse::<std::net::Ipv4Addr>() {
                    if !ip.is_unspecified()
                        && !ip.is_loopback()
                        && !ip.is_multicast()
                        && !ip.is_broadcast()
                    {
                        let latency = fields
                            .get("lat_ms")
                            .and_then(|value| {
                                value
                                    .as_f64()
                                    .or_else(|| value.as_str()?.parse::<f64>().ok())
                            })
                            .filter(|value| value.is_finite() && *value > 0.0);
                        if !output.iter().any(|peer| peer.virtual_ip == ip.to_string()) {
                            let route_type = match cost {
                                Some("Direct") => Some("direct"),
                                Some("Relay") => Some("relay"),
                                _ => None,
                            };
                            output.push(PeerStatus {
                                virtual_ip: ip.to_string(),
                                latency_ms: latency,
                                route_type,
                            });
                        }
                    }
                }
            }
            for value in fields.values() {
                collect_peer_statuses(value, output);
            }
        }
        _ => {}
    }
}

fn parse_peer_statuses(value: &Value) -> Vec<PeerStatus> {
    let mut output = Vec::new();
    collect_peer_statuses(value, &mut output);
    output
}

fn valid_config(cfg: &EngineConfig) -> bool {
    let name = cfg.network_name.strip_prefix("lanora-");
    if name.is_none_or(|s| s.len() != 32 || !s.bytes().all(|c| c.is_ascii_hexdigit())) {
        return false;
    }
    if cfg.network_secret.len() != 64 || !cfg.network_secret.bytes().all(|c| c.is_ascii_hexdigit())
    {
        return false;
    }
    let Ok(url) = url::Url::parse(&cfg.peer_url) else {
        return false;
    };
    matches!(url.scheme(), "tcp" | "udp")
        && url.host_str().is_some()
        && url.port().is_some()
        && url.username().is_empty()
        && url.password().is_none()
        && url.path().is_empty()
        && url.query().is_none()
        && url.fragment().is_none()
}

fn core_dir(app: &tauri::AppHandle) -> Result<PathBuf, String> {
    app.path()
        .resource_dir()
        .map(|p| p.join("resources").join("easytier"))
        .map_err(|e| e.to_string())
}

#[tauri::command]
async fn engine_start(
    state: State<'_, Engine>,
    app: tauri::AppHandle,
    cfg: EngineConfig,
) -> Result<(), String> {
    if !valid_config(&cfg) {
        return Err("Invalid room network configuration".into());
    }
    let mut child = state.child.lock().await;
    if child.is_some() {
        return Err("Network engine is already running".into());
    }
    let data_dir = app.path().app_local_data_dir().map_err(|e| e.to_string())?;
    std::fs::create_dir_all(&data_dir).map_err(|e| e.to_string())?;
    // Bind-check an ephemeral local RPC port instead of colliding with another
    // EasyTier installation on its default 15888 port.
    let listener = std::net::TcpListener::bind("127.0.0.1:0").map_err(|e| e.to_string())?;
    let port = listener.local_addr().map_err(|e| e.to_string())?.port();
    let portal = format!("127.0.0.1:{port}");
    let config = data_dir.join(format!("network-{}-{}.toml", std::process::id(), port));
    let quote = |s: &str| serde_json::to_string(s).unwrap();
    // DHCP is assigned by EasyTier. No exit node or default route is configured.
    let contents = format!("instance_name = \"lanora-room\"\ndhcp = true\nstun_servers = []\nstun_servers_v6 = []\nlisteners = []\nexit_nodes = []\n\n[[peer]]\nuri = {}\n\n[network_identity]\nnetwork_name = {}\nnetwork_secret = {}\n\n[flags]\nenable_encryption = true\nenable_exit_node = false\n", quote(&cfg.peer_url), quote(&cfg.network_name), quote(&cfg.network_secret));
    let mut options = std::fs::OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }
    let written = options
        .open(&config)
        .and_then(|mut file| file.write_all(contents.as_bytes()));
    if let Err(e) = written {
        let _ = std::fs::remove_file(&config);
        return Err(e.to_string());
    }
    drop(listener);
    #[cfg(windows)]
    let binary = "easytier-core.exe";
    #[cfg(not(windows))]
    let binary = "easytier-core";
    let directory = match core_dir(&app) {
        Ok(path) => path,
        Err(e) => {
            let _ = std::fs::remove_file(&config);
            return Err(e);
        }
    };
    let mut command = tokio::process::Command::new(directory.join(binary));
    #[cfg(windows)]
    command.creation_flags(0x08000000); // CREATE_NO_WINDOW
    let launched = command
        .arg("--config-file")
        .arg(&config)
        .arg("--disable-env-parsing")
        // EasyTier 2.6.4 starts its process-level RPC listener before loading
        // the network TOML. Select the app-owned loopback address explicitly.
        .arg("--rpc-portal")
        .arg(&portal)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .kill_on_drop(true)
        .spawn();
    match launched {
        Ok(process) => {
            *child = Some(process);
            *state.config.lock().await = Some(config);
            *state.rpc_port.lock().await = port;
            Ok(())
        }
        Err(e) => {
            let _ = std::fs::remove_file(&config);
            Err(format!("Could not start EasyTier: {e}"))
        }
    }
}

// v2.6.4 `-o json node` exposes ipv4_addr. Never search arbitrary nested
// fields: those include public/interface IPs and configuration secrets.
fn find_ip(value: &Value) -> Option<String> {
    let raw = value.get("ipv4_addr")?.as_str()?.split('/').next()?;
    let ip = raw.parse::<std::net::Ipv4Addr>().ok()?;
    if ip.is_unspecified() || ip.is_loopback() || ip.is_multicast() || ip.is_broadcast() {
        return None;
    }
    Some(ip.to_string())
}

// Only fixed categories leave this native boundary. EasyTier's raw RPC
// payload and error output can contain private network configuration.
fn classify_virtual_ip(
    output: Result<std::io::Result<std::process::Output>, tokio::time::error::Elapsed>,
) -> Result<String, VirtualIpIssue> {
    let output = output.map_err(|_| VirtualIpIssue::RpcTimeout)?
        .map_err(|_| VirtualIpIssue::RpcFailed)?;
    if !output.status.success() {
        return Err(VirtualIpIssue::RpcFailed);
    }
    classify_virtual_ip_json(&output.stdout)
}

fn classify_virtual_ip_json(bytes: &[u8]) -> Result<String, VirtualIpIssue> {
    let value = serde_json::from_slice::<Value>(bytes).map_err(|_| VirtualIpIssue::RpcMalformed)?;
    let fields = value.as_object().ok_or(VirtualIpIssue::RpcMalformed)?;
    match fields.get("ipv4_addr") {
        None | Some(Value::Null) => return Err(VirtualIpIssue::IpMissing),
        Some(Value::String(raw)) if raw.is_empty() => return Err(VirtualIpIssue::IpMissing),
        Some(Value::String(raw)) if raw.split('/').next().is_some_and(|part|
            part.parse::<std::net::Ipv4Addr>().is_ok()) => {},
        _ => return Err(VirtualIpIssue::RpcMalformed),
    }
    find_ip(&value).ok_or(VirtualIpIssue::IpMissing)
}

#[tauri::command]
async fn engine_status(
    state: State<'_, Engine>,
    app: tauri::AppHandle,
) -> Result<EngineStatus, String> {
    let mut child = state.child.lock().await;
    let Some(process) = child.as_mut() else {
        return Ok(EngineStatus {
            running: false,
            virtual_ip: None,
            state: "stopped",
            error: None,
            virtual_ip_issue: None,
        });
    };
    if let Some(code) = process.try_wait().map_err(|e| e.to_string())? {
        *child = None;
        if let Some(path) = state.config.lock().await.take() {
            let _ = std::fs::remove_file(path);
        }
        return Ok(EngineStatus {
            running: false,
            virtual_ip: None,
            state: "failed",
            error: Some(format!("EasyTier exited: {code}")),
            virtual_ip_issue: None,
        });
    }
    let portal = format!("127.0.0.1:{}", *state.rpc_port.lock().await);
    #[cfg(windows)]
    let binary = "easytier-cli.exe";
    #[cfg(not(windows))]
    let binary = "easytier-cli";
    let mut command = tokio::process::Command::new(core_dir(&app)?.join(binary));
    #[cfg(windows)]
    command.creation_flags(0x08000000);
    let output = tokio::time::timeout(
        std::time::Duration::from_secs(4),
        command
            .args(["-p", &portal, "-n", "lanora-room", "-o", "json", "node"])
            .stdin(Stdio::null())
            .kill_on_drop(true)
            .output(),
    )
    .await;
    let (ip, issue) = match classify_virtual_ip(output) {
        Ok(ip) => (Some(ip), None),
        Err(issue) => (None, Some(issue)),
    };
    Ok(EngineStatus {
        running: true,
        state: if ip.is_some() {
            "tunnel_ready"
        } else {
            "connecting"
        },
        virtual_ip: ip,
        error: None,
        virtual_ip_issue: issue,
    })
}

#[tauri::command]
async fn engine_peers(
    state: State<'_, Engine>,
    app: tauri::AppHandle,
) -> Result<Vec<PeerStatus>, String> {
    if state.child.lock().await.is_none() {
        return Ok(Vec::new());
    }
    let portal = format!("127.0.0.1:{}", *state.rpc_port.lock().await);
    #[cfg(windows)]
    let binary = "easytier-cli.exe";
    #[cfg(not(windows))]
    let binary = "easytier-cli";
    let mut command = tokio::process::Command::new(core_dir(&app)?.join(binary));
    #[cfg(windows)]
    command.creation_flags(0x08000000);
    let output = tokio::time::timeout(
        std::time::Duration::from_secs(4),
        command
            .args(["-p", &portal, "-n", "lanora-room", "-o", "json", "peer"])
            .stdin(Stdio::null())
            .kill_on_drop(true)
            .output(),
    )
    .await;
    match output {
        Ok(Ok(result)) if result.status.success() => {
            let value = serde_json::from_slice::<Value>(&result.stdout).unwrap_or(Value::Null);
            Ok(parse_peer_statuses(&value))
        }
        _ => Ok(Vec::new()),
    }
}

#[tauri::command]
async fn engine_stop(state: State<'_, Engine>) -> Result<(), String> {
    let mut guard = state.child.lock().await;
    if let Some(child) = guard.as_mut() {
        if child.try_wait().map_err(|e| e.to_string())?.is_none() {
            child.kill().await.map_err(|e| e.to_string())?;
        }
    }
    *guard = None;
    if let Some(path) = state.config.lock().await.take() {
        let _ = std::fs::remove_file(path);
    }
    Ok(())
}

fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_updater::Builder::new().build())
        .plugin(tauri_plugin_process::init())
        .manage(Engine {
            child: Mutex::new(None),
            config: Mutex::new(None),
            rpc_port: Mutex::new(0),
        })
        .invoke_handler(tauri::generate_handler![
            engine_start,
            engine_status,
            engine_peers,
            engine_stop
        ])
        .on_window_event(|window, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                api.prevent_close();
                let window = window.clone();
                tauri::async_runtime::spawn(async move {
                    if engine_stop(window.state::<Engine>()).await.is_ok() {
                        // This is a single-window app. Destroying only the webview
                        // can leave the platform event loop alive after close.
                        window.app_handle().exit(0);
                    }
                });
            }
        })
        .run(tauri::generate_context!())
        .expect("failed to run LANORA");
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn reads_only_reported_overlay_ip() {
        assert_eq!(
            find_ip(&serde_json::json!({"ipv4_addr":"10.126.1.2/24"})),
            Some("10.126.1.2".into())
        );
        assert_eq!(
            find_ip(&serde_json::json!({"ip_list":{"ipv4":"192.168.1.2"}})),
            None
        );
        assert_eq!(find_ip(&serde_json::json!({"ipv4_addr":"0.0.0.0"})), None);
        assert_eq!(
            find_ip(&serde_json::json!({"ipv4_addr":"not an address"})),
            None
        );
    }
    #[test]
    fn classifies_ip_rpc_without_exporting_its_output() {
        assert_eq!(
            classify_virtual_ip_json(br#"{"ipv4_addr":"10.126.1.2/24"}"#),
            Ok("10.126.1.2".into())
        );
        for text in [r#"{"template":"credential"}"#, r#"{"ipv4_addr":"0.0.0.0"}"#, r#"{"ipv4_addr":null}"#] {
            assert_eq!(classify_virtual_ip_json(text.as_bytes()), Err(VirtualIpIssue::IpMissing));
        }
        for text in [r#"[]"#, r#"{"ipv4_addr":42}"#, r#"{"ipv4_addr":"untrusted data"}"#, "not json"] {
            assert_eq!(classify_virtual_ip_json(text.as_bytes()), Err(VirtualIpIssue::RpcMalformed));
        }
        let status = EngineStatus {
            running: true,
            virtual_ip: None,
            state: "connecting",
            error: None,
            virtual_ip_issue: Some(VirtualIpIssue::RpcMalformed),
        };
        let report = serde_json::to_value(status).unwrap();
        assert_eq!(report["virtualIpIssue"], "rpc_malformed");
        assert!(report["error"].is_null());
    }

    #[test]
    fn parses_real_easy_tier_peer_rows_and_keeps_unknown_latency_unknown() {
        let peers = parse_peer_statuses(&serde_json::json!([
            {"ipv4":"10.126.0.1","cost":"Local","lat_ms":"0.00"},
            {"ipv4":"10.126.0.2","cost":"Direct","lat_ms":"24.50"},
            {"cidr":"10.126.0.3/24","cost":"Relay","lat_ms":"0.00"},
            {"ipv4":"127.0.0.1","cost":"Direct","lat_ms":"1.00"},
            {"ipv4":"10.126.0.4","cost":"Unknown","lat_ms":"12.00"},
            {"ipv4":"10.126.0.5","cost":"Offline","lat_ms":"10.00"}
        ]));
        assert_eq!(
            peers,
            vec![
                PeerStatus {
                    virtual_ip: "10.126.0.2".into(),
                    latency_ms: Some(24.5),
                    route_type: Some("direct"),
                },
                PeerStatus {
                    virtual_ip: "10.126.0.3".into(),
                    latency_ms: None,
                    route_type: Some("relay"),
                },
            ]
        );
    }

    #[test]
    fn refuses_commands_and_untrusted_network_names() {
        let mut c = EngineConfig {
            network_name: format!("lanora-{}", "a".repeat(32)),
            network_secret: "b".repeat(64),
            peer_url: "tcp://example.org:11010".into(),
        };
        assert!(valid_config(&c));
        c.peer_url = "tcp://user:password@example.org:11010".into();
        assert!(!valid_config(&c));
        c.peer_url = "file:///bin/sh".into();
        assert!(!valid_config(&c));
    }
}
