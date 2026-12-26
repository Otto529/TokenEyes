use super::{files, lines, timestamp, Snapshot, Tokens};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine};
use serde_json::Value;
use std::{collections::HashSet, fs, path::Path};

#[derive(PartialEq)]
pub(super) struct Identity {
    account: String,
    user: String,
    pub email: String,
    pub plan: Option<String>,
}

// Local metadata for matching sessions only. Authentication stays with Codex.
pub(super) fn identity(profile: &Path) -> Option<Identity> {
    let auth: Value = serde_json::from_slice(&fs::read(profile.join("auth.json")).ok()?).ok()?;
    let tokens = &auth["tokens"];
    let jwt = tokens["id_token"].as_str()?;
    let parts: Vec<_> = jwt.split('.').collect();
    if parts.len() != 3 {
        return None;
    }
    let claims: Value = serde_json::from_slice(
        &URL_SAFE_NO_PAD
            .decode(parts[1].trim_end_matches('='))
            .ok()?,
    )
    .ok()?;
    Some(Identity {
        account: tokens["account_id"].as_str()?.into(),
        user: claims["https://api.openai.com/auth"]["chatgpt_user_id"]
            .as_str()?
            .into(),
        email: claims["email"].as_str()?.into(),
        plan: claims["https://api.openai.com/auth"]["chatgpt_plan_type"]
            .as_str()
            .map(str::to_owned),
    })
}

pub(super) fn read(root: &Path, identity: &Identity, out: &mut Snapshot) {
    let mut seen = HashSet::new();
    for folder in ["sessions", "archived_sessions"] {
        for file in files(&root.join(folder), out) {
            let mut project = None;
            let mut model = String::new();
            let mut previous = Tokens::default();
            lines(&file, out, |line, out| {
                if project.is_some()
                    && !line.contains("\"token_count\"")
                    && !line.contains("\"turn_context\"")
                {
                    return true;
                }
                let Ok(event) = serde_json::from_str::<Value>(line) else {
                    out.incomplete = true;
                    return project.is_some();
                };
                let p = &event["payload"];
                let Some(path) = &project else {
                    let Some(id) = p["id"].as_str() else {
                        return false;
                    };
                    if event["type"] != "session_meta"
                        || p["creator_account_id"] != identity.account
                        || p["creator_user_id"] != identity.user
                        || !seen.insert(id.to_owned())
                    {
                        return false;
                    }
                    project = Some(p["cwd"].as_str().unwrap_or("未知目录").to_owned());
                    return true;
                };
                if event["type"] == "turn_context" {
                    model = p["model"].as_str().unwrap_or_default().into();
                } else if p["type"] == "token_count" {
                    if out.limits.is_none() && p["rate_limits"].is_object() {
                        if let Some(date) = timestamp(&event["timestamp"]) {
                            let at = date.timestamp();
                            if out.log_limits.as_ref().is_none_or(|(last, _)| at >= *last) {
                                if let Some(limits) = super::quota::parse_limits(&p["rate_limits"])
                                {
                                    out.log_limits = Some((at, limits));
                                }
                            }
                        }
                    }
                    let t = &p["info"]["total_token_usage"];
                    if t.is_null() {
                        return true;
                    }
                    let (Some(date), Some(input), Some(output), Some(total)) = (
                        timestamp(&event["timestamp"]),
                        t["input_tokens"].as_u64(),
                        t["output_tokens"].as_u64(),
                        t["total_tokens"].as_u64(),
                    ) else {
                        out.incomplete = true;
                        return true;
                    };
                    if total < previous.total {
                        previous = Tokens::default();
                    }
                    out.record(
                        date,
                        path,
                        &model,
                        Tokens {
                            input: input.saturating_sub(previous.input),
                            output: output.saturating_sub(previous.output),
                            total: total - previous.total,
                        },
                    );
                    previous = Tokens {
                        input,
                        output,
                        total,
                    };
                }
                true
            });
        }
    }
}
