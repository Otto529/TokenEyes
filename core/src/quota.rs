use super::timestamp;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::{
    io::{BufRead, BufReader, Read, Write},
    path::Path,
    process::{ChildStdin, ChildStdout, Command, Stdio},
    sync::mpsc,
    thread,
    time::{Duration, Instant},
};

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Limits {
    #[serde(alias = "plan_type")]
    plan_type: Option<String>,
    primary: Option<Window>,
    secondary: Option<Window>,
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Window {
    #[serde(alias = "used_percent")]
    used_percent: f64,
    #[serde(alias = "window_minutes")]
    window_duration_mins: Option<i64>,
    #[serde(alias = "resets_at")]
    resets_at: Option<f64>,
}

pub(super) fn parse_limits(value: &Value) -> Option<Limits> {
    let result: Limits = serde_json::from_value(value.clone()).ok()?;
    if result.primary.is_none() && result.secondary.is_none() {
        return None;
    }
    for window in [&result.primary, &result.secondary].into_iter().flatten() {
        if !(0.0..=100.0).contains(&window.used_percent)
            || window.resets_at.is_some_and(|v| !(0.0..=1e11).contains(&v))
        {
            return None;
        }
    }
    Some(result)
}

fn run(
    mut command: Command,
    timeout: u64,
    wait_for_exit: bool,
    read: fn(ChildStdin, ChildStdout) -> Option<Limits>,
) -> Option<Limits> {
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        command.creation_flags(0x08000000); // CREATE_NO_WINDOW
    }
    let mut child = command
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let input = child.stdin.take()?;
    let output = child.stdout.take()?;
    let deadline = Instant::now() + Duration::from_secs(timeout);
    let (send, recv) = mpsc::channel();
    let worker = thread::Builder::new().spawn(move || {
        let _ = send.send(read(input, output));
    });
    let result = if worker.is_ok() {
        recv.recv_timeout(Duration::from_secs(timeout))
            .ok()
            .flatten()
    } else {
        None
    };
    if wait_for_exit && result.is_some() {
        while Instant::now() < deadline {
            match child.try_wait() {
                Ok(Some(status)) => return result.filter(|_| status.success()),
                Ok(None) => thread::sleep(Duration::from_millis(10)),
                Err(_) => break,
            }
        }
    }
    let _ = child.kill();
    let _ = child.wait();
    if wait_for_exit {
        None
    } else {
        result
    }
}

pub(super) fn codex(cli: &Path, profile: &Path, custom: bool) -> Option<Limits> {
    let mut command = Command::new(cli);
    command.arg("app-server").env("CODEX_HOME", profile);
    for key in ["OPENAI_API_KEY", "CODEX_API_KEY", "CODEX_ACCESS_TOKEN"] {
        command.env_remove(key);
    }
    if custom {
        command.args(["-c", "cli_auth_credentials_store=\"file\""]);
    }
    run(command, 25, false, |mut input, output| {
        let mut lines = BufReader::new(output).lines();
        let requests = [
            r#"{"id":0,"method":"initialize","params":{"clientInfo":{"name":"tokeneyes","version":"1"}}}"#,
            concat!(
                r#"{"method":"initialized","params":{}}"#,
                "\n",
                r#"{"id":1,"method":"account/rateLimits/read","params":{}}"#
            ),
        ];
        for (id, request) in requests.iter().enumerate() {
            writeln!(input, "{request}").ok()?;
            loop {
                let msg: Value = serde_json::from_str(&lines.next()?.ok()?).ok()?;
                if msg["id"].as_u64() != Some(id as u64) {
                    continue;
                }
                if !msg["result"].is_object() {
                    return None;
                }
                if id == 0 {
                    break;
                }
                return parse_limits(&msg["result"]["rateLimits"]);
            }
        }
        None
    })
}

pub(super) fn gemini(cli: &Path, home: &Path) -> Option<Limits> {
    let mut command = Command::new(cli);
    command.args(["usage", "--json"]).current_dir(home);
    run(command, 12, true, |input, output| {
        drop(input);
        let value = serde_json::from_reader(output.take(4 * 1024 * 1024)).ok()?;
        parse_gemini(&value)
    })
}

fn parse_gemini(value: &Value) -> Option<Limits> {
    let payload = value.pointer("/command/data").unwrap_or(value);
    let groups = payload["groups"].as_array()?;
    let window = |id: &str, minutes: i64| {
        let bucket = groups
            .iter()
            .filter_map(|g| g["buckets"].as_array())
            .flatten()
            .find(|v| v["id"] == id)?;
        let remaining = bucket["remaining_fraction"]
            .as_f64()
            .filter(|n| (0.0..=1.0).contains(n))?;
        Some(Window {
            used_percent: 100.0 - remaining * 100.0,
            window_duration_mins: Some(minutes),
            resets_at: timestamp(&bucket["reset_time"])
                .map(|d| d.timestamp_millis() as f64 / 1000.0),
        })
    };
    let primary = window("gemini-5h", 300);
    let secondary = window("gemini-weekly", 10080);
    if primary.is_none() && secondary.is_none() {
        return None;
    }
    Some(Limits {
        plan_type: None,
        primary,
        secondary,
    })
}

#[test]
fn only_gemini_buckets() {
    let sample = serde_json::json!({"command":{"data":{"groups":[{"buckets":[{"id":"gemini-5h","remaining_fraction":0.8,"reset_time":"2026-02-10T12:00:00Z"},{"id":"3p-weekly","remaining_fraction":0.7}]}]}}});
    let result = parse_gemini(&sample).unwrap();
    let primary = result.primary.unwrap();
    assert_eq!(primary.used_percent, 20.0);
    assert!(primary.resets_at.is_some() && result.secondary.is_none());
}
