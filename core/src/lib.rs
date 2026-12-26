mod codex;
mod quota;
mod transcripts;
mod version;
mod workbuddy;

use chrono::{DateTime, Local};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::{
    collections::BTreeMap,
    ffi::{c_char, CStr, CString},
    fs::File,
    io::{BufRead, BufReader},
    path::{Path, PathBuf},
    ptr,
};
use walkdir::WalkDir;

#[derive(Deserialize)]
#[serde(rename_all = "lowercase")]
enum Source {
    Identity,
    Codex,
    Gemini,
    Claude,
    WorkBuddy,
}

#[derive(Deserialize)]
struct Request {
    source: Source,
    home: PathBuf,
    profile: Option<PathBuf>,
    cli: Option<PathBuf>,
}

#[derive(Default, Serialize, Clone, Copy)]
struct Tokens {
    input: u64,
    output: u64,
    total: u64,
}

impl Tokens {
    fn add(&mut self, t: Tokens) {
        self.input += t.input;
        self.output += t.output;
        self.total += t.total;
    }
}

#[derive(Default, Serialize)]
struct Day {
    projects: BTreeMap<String, Tokens>,
    models: BTreeMap<String, BTreeMap<String, Tokens>>,
}

#[derive(Default, Serialize)]
#[serde(rename_all = "camelCase")]
struct Snapshot {
    email: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    plan_type: Option<String>,
    limits: Option<quota::Limits>,
    #[serde(skip_serializing_if = "Option::is_none")]
    log_limits: Option<(i64, quota::Limits)>,
    days: BTreeMap<String, Day>,
    buddy_calls: Vec<workbuddy::Call>,
    incomplete: bool,
    #[serde(skip)]
    accumulated: Tokens,
}

impl Snapshot {
    fn record(&mut self, date: DateTime<Local>, project: &str, model: &str, tokens: Tokens) {
        if tokens.total == 0 {
            return;
        }
        // Keep the aggregate representable by the signed counters in both UI hosts.
        let fits = |current: u64, delta: u64| delta <= i64::MAX as u64 - current;
        if !fits(self.accumulated.input, tokens.input)
            || !fits(self.accumulated.output, tokens.output)
            || !fits(self.accumulated.total, tokens.total)
        {
            self.incomplete = true;
            return;
        }
        self.accumulated.add(tokens);
        let day = self.days.entry(date.date_naive().to_string()).or_default();
        let model = match model.trim() {
            "" => "未知模型",
            value => value,
        };
        day.projects.entry(project.into()).or_default().add(tokens);
        day.models
            .entry(project.into())
            .or_default()
            .entry(model.into())
            .or_default()
            .add(tokens);
    }

    fn read(request: Request) -> Self {
        let mut result = Self::default();
        let home = &request.home;
        let cli = request.cli.as_deref();
        match request.source {
            Source::Identity | Source::Codex => {
                let root = home.join(".codex");
                let profile = request.profile.as_deref().unwrap_or(&root);
                let Some(identity) = codex::identity(profile) else {
                    return Self {
                        incomplete: true,
                        ..Self::default()
                    };
                };
                if matches!(request.source, Source::Codex) {
                    result.limits =
                        cli.and_then(|path| quota::codex(path, profile, profile != root));
                    codex::read(&root, &identity, &mut result);
                    if codex::identity(profile).as_ref() != Some(&identity) {
                        return Self {
                            incomplete: true,
                            ..Self::default()
                        };
                    }
                }
                result.email = Some(identity.email);
                result.plan_type = identity.plan;
            }
            Source::Claude => transcripts::read(home, false, &mut result),
            Source::Gemini => {
                result.limits = cli.and_then(|path| quota::gemini(path, home));
                transcripts::read(home, true, &mut result);
            }
            Source::WorkBuddy => workbuddy::read(&home.join(".workbuddy"), &mut result),
        }
        result
    }
}

fn timestamp(value: &Value) -> Option<DateTime<Local>> {
    Some(
        DateTime::parse_from_rfc3339(value.as_str()?)
            .ok()?
            .with_timezone(&Local),
    )
}

fn count(value: &Value) -> Option<u64> {
    value.as_u64().filter(|n| *n <= i32::MAX as u64)
}

fn files(root: &Path, out: &mut Snapshot) -> Vec<PathBuf> {
    if matches!(root.try_exists(), Ok(false)) {
        return vec![];
    }
    let mut paths = vec![];
    for item in WalkDir::new(root).sort_by_file_name() {
        match item {
            Ok(f)
                if f.file_type().is_file()
                    && f.path().extension().is_some_and(|x| x == "jsonl") =>
            {
                paths.push(f.into_path())
            }
            Err(_) => out.incomplete = true,
            _ => {}
        }
    }
    paths
}

// Stop at session boundaries without decoding the rest of another account's log.
fn lines(path: &Path, out: &mut Snapshot, mut visit: impl FnMut(&str, &mut Snapshot) -> bool) {
    let Ok(file) = File::open(path) else {
        out.incomplete = true;
        return;
    };
    for line in BufReader::new(file).lines() {
        let Ok(line) = line else {
            out.incomplete = true;
            break;
        };
        if !line.is_empty() && !visit(&line, out) {
            break;
        }
    }
}

/// # Safety
/// The host passes a live NUL-terminated request and trusted local paths.
#[no_mangle]
pub unsafe extern "C" fn tokeneyes_read(input: *const c_char) -> *mut c_char {
    if input.is_null() {
        return ptr::null_mut();
    }
    std::panic::catch_unwind(|| {
        let req: Request =
            serde_json::from_slice(unsafe { CStr::from_ptr(input) }.to_bytes()).ok()?;
        if !req.home.is_absolute()
            || req
                .cli
                .iter()
                .chain(req.profile.iter())
                .any(|p| !p.is_absolute())
        {
            return None;
        }
        let data = serde_json::to_vec(&Snapshot::read(req)).ok()?;
        Some(CString::new(data).ok()?.into_raw())
    })
    .ok()
    .flatten()
    .unwrap_or(ptr::null_mut())
}

/// # Safety
/// Accepts only NULL or a still-owned pointer returned by tokeneyes_read.
#[no_mangle]
pub unsafe extern "C" fn tokeneyes_free(result: *mut c_char) {
    if !result.is_null() {
        drop(unsafe { CString::from_raw(result) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
    use serde_json::json;
    use std::fs;

    #[test]
    fn invalid_ffi_requests() {
        unsafe {
            assert!(tokeneyes_read(ptr::null()).is_null());
            for data in ["{}", r#"{"source":"claude","home":"relative"}"#] {
                let req = CString::new(data).unwrap();
                assert!(tokeneyes_read(req.as_ptr()).is_null());
            }
            tokeneyes_free(ptr::null_mut());
        }
    }

    #[test]
    fn codex_profile_archive_reset_and_model_change() {
        let home = std::env::temp_dir().join(format!(
            "tokeneyes-{}-{}",
            std::process::id(),
            chrono::Utc::now().timestamp_micros()
        ));
        fs::create_dir(&home).unwrap();
        let profile = home.join("profile");
        fs::create_dir(&profile).unwrap();
        let claims = json!({"https://api.openai.com/auth":{"chatgpt_user_id":"user"},"email":"test@example.org"});
        let jwt = format!("x.{}.x", URL_SAFE_NO_PAD.encode(claims.to_string()));
        let auth = json!({"tokens":{"account_id":"account","id_token":jwt}});
        fs::write(profile.join("auth.json"), auth.to_string()).unwrap();
        let log = r#"{"type":"session_meta","payload":{"creator_account_id":"account","creator_user_id":"user","id":"session","cwd":"demo"}}
{"type":"turn_context","payload":{"model":"a"}}
{"timestamp":"2026-01-01T12:00:00Z","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":32,"window_minutes":300}}}}
{"timestamp":"2025-12-31T12:00:00Z","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":12}}}}
{"timestamp":"2026-01-01T12:00:00.123Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":9,"output_tokens":1,"total_tokens":10}}}}
{"type":"turn_context","payload":{"model":"b"}}
{"timestamp":"2026-01-01T12:00:00.456Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":11,"output_tokens":2,"total_tokens":13}}}}
{"timestamp":"2026-01-01T12:00:00Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1,"output_tokens":1,"total_tokens":2}}}}"#;
        for dir in ["sessions", "archived_sessions"] {
            let path = home.join(".codex").join(dir);
            fs::create_dir_all(&path).unwrap();
            fs::write(path.join("one.jsonl"), log).unwrap();
            fs::write(
                path.join("foreign.jsonl"),
                log.replace("session\"", "other\"")
                    .replace("\"user\"", "\"foreign\""),
            )
            .unwrap();
        }
        let request = json!({"source":"codex","home":home,"profile":profile});
        let req = CString::new(request.to_string()).unwrap();
        let response = unsafe {
            let raw = tokeneyes_read(req.as_ptr());
            assert!(!raw.is_null());
            let data = CStr::from_ptr(raw).to_string_lossy().into_owned();
            tokeneyes_free(raw);
            data
        };
        fs::remove_dir_all(&home).unwrap();
        assert!(!response.contains(&jwt));
        let snap: Value = serde_json::from_str(&response).unwrap();
        assert_eq!(snap["email"], "test@example.org");
        assert_eq!(snap["incomplete"], false);
        assert!(snap["limits"].is_null());
        assert_eq!(snap["logLimits"][0], 1767268800);
        assert_eq!(snap["logLimits"][1]["primary"]["usedPercent"], 32.0);
        assert_eq!(snap["logLimits"][1]["primary"]["windowDurationMins"], 300);
        let day = snap["days"].as_object().unwrap().values().next().unwrap();
        assert_eq!(
            day["projects"]["demo"],
            json!({"input":12,"output":3,"total":15})
        );
        assert_eq!(day["models"]["demo"]["a"]["total"], 10);
        assert_eq!(day["models"]["demo"]["b"]["total"], 5);
    }
}
