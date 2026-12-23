use serde_json::{json, Value};
use std::{fs, io::Write, os::unix::fs::OpenOptionsExt, path::Path};
const EVENTS: &[&str] = &[
    "SessionStart",
    "UserPromptSubmit",
    "PreToolUse",
    "PostToolUse",
    "PostToolUseFailure",
    "Notification",
    "PermissionRequest",
    "SubagentStart",
    "SubagentStop",
    "Stop",
    "SessionEnd",
];
const CMD: &str = r#"curl -q -s -m 1 --noproxy '*' --config "$HOME/.pixel-office/endpoint" --data-binary @- >/dev/null 2>&1 || true"#;
pub fn save(path: &Path, data: &[u8]) -> std::io::Result<()> {
    let tmp = path.with_extension(uuid::Uuid::new_v4().to_string());
    let mut f = fs::OpenOptions::new()
        .create_new(true)
        .write(true)
        .mode(0o600)
        .open(&tmp)?;
    f.write_all(data)?;
    f.sync_all()?;
    fs::rename(tmp, path)
}
fn entry(event: &str) -> Value {
    if event == "PermissionRequest" {
        return json!({"matcher":"*","hooks":[{"type":"command","command":r#"curl -q -s -m 295 --noproxy '*' --config "$HOME/.pixel-office/endpoint" --data-binary @- 2>/dev/null || true"#,"timeout":300}]});
    }
    let mut v = json!({"hooks":[{"type":"command","command":CMD,"async":true,"timeout":2}]});
    if event == "Notification" {
        v["matcher"] = json!("permission_prompt|idle_prompt|elicitation_dialog|agent_needs_input")
    }
    v
}
#[derive(PartialEq, Debug)]
pub enum State {
    Missing,
    Outdated,
    Current,
}
/// True for every version of the hooks this app has written.
fn ours(v: &Value) -> bool {
    v["hooks"].as_array().is_some_and(|a| {
        !a.is_empty()
            && a.iter().all(|h| {
                h["command"]
                    .as_str()
                    .is_some_and(|c| c.starts_with("curl ") && c.contains("/.pixel-office/endpoint"))
            })
    })
}
pub fn state(path: &Path) -> State {
    let v: Value = fs::read(path)
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default();
    let list = |k: &str| v["hooks"][k].as_array().map(Vec::as_slice).unwrap_or_default();
    if EVENTS.iter().all(|k| list(k).contains(&entry(k))) {
        State::Current
    } else if EVENTS.iter().any(|k| list(k).iter().any(ours)) {
        State::Outdated
    } else {
        State::Missing
    }
}
pub fn change(path: &Path, on: bool) -> Result<(), Box<dyn std::error::Error>> {
    if path.is_symlink() {
        return Err("Sembolik bağlantılı ayarlar otomatik değiştirilemez".into());
    }
    static WRITE: std::sync::Mutex<()> = std::sync::Mutex::new(());
    let _guard = WRITE.lock().map_err(|_| "Ayar kilidi alınamadı")?;
    let old = match fs::read(path) {
        Ok(b) => Some(b),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => None,
        Err(e) => return Err(e.into()),
    };
    let mut v: Value = serde_json::from_slice(old.as_deref().unwrap_or(b"{}"))?;
    let before = v.clone();
    let hooks = v
        .as_object_mut()
        .ok_or("settings.json geçersiz")?
        .entry("hooks")
        .or_insert(json!({}))
        .as_object_mut()
        .ok_or("hooks geçersiz")?;
    for &k in EVENTS {
        if !on && !hooks.contains_key(k) {
            continue;
        }
        let a = hooks
            .entry(k)
            .or_insert(json!([]))
            .as_array_mut()
            .ok_or("hook listesi geçersiz")?;
        let n = a.len();
        a.retain(|x| !ours(x));
        if on {
            a.push(entry(k))
        } else if n > 0 && a.is_empty() {
            hooks.remove(k);
        }
    }
    if hooks.is_empty() {
        v.as_object_mut().unwrap().remove("hooks");
    }
    if v == before {
        return Ok(());
    }
    fs::create_dir_all(path.parent().unwrap())?;
    if let Some(b) = old {
        save(
            &path.with_extension(format!("json.pixel-office-{}.bak", uuid::Uuid::new_v4())),
            &b,
        )?;
        if fs::read(path)? != b {
            return Err("Ayarlar değişti, yeniden dene".into());
        }
    } else if path.try_exists()? {
        return Err("Ayarlar değişti, yeniden dene".into());
    }
    save(path, &serde_json::to_vec_pretty(&v)?)?;
    Ok(())
}
#[test]
fn reversible() {
    let dir = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
    let p = dir.join("settings.json");
    fs::create_dir(&dir).unwrap();
    let v = json!({"theme":"dark","hooks":{"Stop":[{"hooks":[{"command":"echo ok"}]}]}});
    save(&p, v.to_string().as_bytes()).unwrap();
    change(&p, true).unwrap();
    change(&p, true).unwrap();
    assert_eq!(state(&p), State::Current);
    assert_eq!(fs::read_dir(&dir).unwrap().count(), 2);
    change(&p, false).unwrap();
    assert_eq!(fs::read_dir(&dir).unwrap().count(), 3);
    assert_eq!(
        serde_json::from_slice::<Value>(&fs::read(p).unwrap()).unwrap(),
        v
    );
    fs::remove_dir_all(dir).unwrap()
}
#[test]
fn replaces_older_hooks() {
    let dir = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
    fs::create_dir(&dir).unwrap();
    let p = dir.join("settings.json");
    let mut old = entry("PermissionRequest");
    old["matcher"] = json!("Bash");
    let other = json!({"matcher":"Bash","hooks":[{"type":"command","command":"guard"}]});
    save(&p, json!({"hooks":{"PermissionRequest":[old, other]}}).to_string().as_bytes()).unwrap();
    assert_eq!(state(&p), State::Outdated);
    change(&p, true).unwrap();
    let v: Value = serde_json::from_slice(&fs::read(&p).unwrap()).unwrap();
    assert_eq!(v["hooks"]["PermissionRequest"], json!([other, entry("PermissionRequest")]));
    change(&p, false).unwrap();
    let v: Value = serde_json::from_slice(&fs::read(&p).unwrap()).unwrap();
    assert_eq!(v, json!({"hooks":{"PermissionRequest":[other]}}));
    fs::remove_dir_all(dir).unwrap()
}
